#include "backend.h"

#include <QFileInfo>
#include <QStandardPaths>
#include <QStringList>
#include <unistd.h>

namespace {
constexpr int scanTimeoutMs = 30000;
constexpr int startTimeoutMs = 15000;

QString diskField(const QString &value)
{
    QString text = value;
    text.remove(QChar(0x1e));
    text.remove(QChar(0x1f));
    return text.trimmed();
}
} // namespace

QString installerHelperPath()
{
    const QString override = qEnvironmentVariable("SILEN_INSTALLER_HELPER");
    if (!override.isEmpty())
        return override;
    return QStringLiteral("/usr/libexec/silen/install-system");
}

QByteArray InstallRequest::serialize() const
{
    QByteArray data;
    const QStringList fields{disk, sequence, confirmation, username, hostname,
                             keyboard, keyboardVariant, timezone, language, locale, password,
                             desktop};
    for (const auto &field : fields) {
        data += field.toUtf8();
        data += '\0';
    }
    return data;
}

DiskScanner::DiskScanner(QObject *parent) : QObject(parent)
{
    m_process.setProcessChannelMode(QProcess::SeparateChannels);
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, [this] {
        if (!m_busy)
            return;
        m_process.kill();
        m_process.waitForFinished(2000);
        complete({}, QStringLiteral("Disk discovery timed out. Try scanning again."));
    });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            complete({}, QStringLiteral("Disk discovery could not start. The installer helper is missing."));
    });
    connect(&m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        if (m_timeout.isActive())
            m_timeout.stop();
        if (!m_busy)
            return;
        const QString error = QString::fromUtf8(m_process.readAllStandardError()).trimmed();
        if (code != 0 || status != QProcess::NormalExit) {
            complete({}, error.isEmpty() ? QStringLiteral("Disk discovery failed.") : error);
            return;
        }
        const auto disks = parse(m_process.readAllStandardOutput());
        complete(disks, disks.isEmpty() ? QStringLiteral("No eligible installation disks were found.") : QString());
    });
}

bool DiskScanner::busy() const
{
    return m_busy;
}

void DiskScanner::scan()
{
    if (m_busy)
        return;
    m_busy = true;
    m_timeout.start(scanTimeoutMs);
    m_process.start(installerHelperPath(), {QStringLiteral("--list")});
}

void DiskScanner::complete(const QList<DiskInfo> &disks, const QString &error)
{
    if (!m_busy)
        return;
    m_busy = false;
    if (m_timeout.isActive())
        m_timeout.stop();
    emit finished(disks, error);
}

QList<DiskInfo> DiskScanner::parse(const QByteArray &data)
{
    QList<DiskInfo> disks;
    for (const auto &record : data.split('\x1e')) {
        if (record.trimmed().isEmpty())
            continue;
        const auto fields = record.split('\x1f');
        if (fields.size() < 8)
            continue;
        DiskInfo disk;
        disk.path = diskField(QString::fromUtf8(fields.at(0)));
        disk.sequence = diskField(QString::fromUtf8(fields.at(1)));
        disk.bytes = QString::fromUtf8(fields.at(2)).toULongLong();
        disk.vendor = diskField(QString::fromUtf8(fields.at(3)));
        disk.model = diskField(QString::fromUtf8(fields.at(4)));
        disk.eligible = diskField(QString::fromUtf8(fields.at(5))) == QStringLiteral("yes");
        disk.status = diskField(QString::fromUtf8(fields.at(6)));
        const QString partitions = QString::fromUtf8(fields.at(7)).trimmed();
        if (!partitions.isEmpty()) {
            for (const auto &entry : partitions.split(';')) {
                const auto parts = entry.split('|');
                if (parts.size() < 4)
                    continue;
                PartitionInfo info;
                info.path = diskField(parts.at(0));
                info.size = diskField(parts.at(1));
                info.type = diskField(parts.at(2));
                info.mountpoint = diskField(parts.at(3));
                disk.partitions.append(info);
            }
        }
        if (!disk.path.isEmpty())
            disks.append(disk);
    }
    return disks;
}

InstallBackend::InstallBackend(QObject *parent) : QObject(parent)
{
    m_process.setProcessChannelMode(QProcess::MergedChannels);
    m_startTimeout.setSingleShot(true);
    connect(&m_startTimeout, &QTimer::timeout, this, [this] {
        if (m_state != State::Starting)
            return;
        m_process.kill();
        m_process.waitForFinished(2000);
        fail(QStringLiteral("The installation helper did not start. Check that the live session allows passwordless sudo."));
    });
    connect(&m_process, &QProcess::started, this, [this] {
        m_startTimeout.stop();
        setState(State::Running);
        const qint64 written = m_process.write(m_request);
        m_process.closeWriteChannel();
        m_request.fill('\0');
        m_request.clear();
        if (written < 0)
            fail(QStringLiteral("The installation request could not be sent to the helper."));
    });
    connect(&m_process, &QProcess::readyReadStandardOutput, this, &InstallBackend::consumeOutput);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        m_startTimeout.stop();
        fail(QStringLiteral("The installation helper could not be started. Check sudo and unshare in the live image."));
    });
    connect(&m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        consumeOutput();
        if (!m_buffer.isEmpty()) {
            const QString line = QString::fromUtf8(m_buffer).trimmed();
            m_buffer.clear();
            if (!line.isEmpty())
                processLine(line);
        }
        if (m_done)
            return;
        if (code == 0 && status == QProcess::NormalExit && m_verified) {
            m_done = true;
            setState(State::Succeeded);
            emit finished(true, QStringLiteral("Installation completed and the installed system was verified."));
            return;
        }
        if (code == 0 && status == QProcess::NormalExit) {
            fail(QStringLiteral("The helper exited without verifying the installed system."));
            return;
        }
        QString message = m_lastError;
        if (message.isEmpty())
            message = m_lastLine.isEmpty()
                ? (status == QProcess::CrashExit
                       ? QStringLiteral("The installation helper crashed.")
                       : QStringLiteral("The installation helper exited with status %1.").arg(code))
                : m_lastLine;
        fail(message);
    });
}

InstallBackend::~InstallBackend()
{
    m_request.fill('\0');
    if (m_process.state() != QProcess::NotRunning) {
        m_process.kill();
        m_process.waitForFinished(2000);
    }
}

InstallBackend::State InstallBackend::state() const
{
    return m_state;
}

bool InstallBackend::busy() const
{
    return m_state == State::Starting || m_state == State::Running;
}

bool InstallBackend::verified() const
{
    return m_verified;
}

const QString &InstallBackend::lastError() const
{
    return m_lastError;
}

void InstallBackend::start(const InstallRequest &request)
{
    if (m_state == State::Starting || m_state == State::Running)
        return;

    m_buffer.clear();
    m_lastError.clear();
    m_lastLine.clear();
    m_verified = false;
    m_done = false;

    const QString helper = installerHelperPath();
    if (!QFileInfo(helper).isExecutable()) {
        fail(QStringLiteral("The installer helper is missing at %1.").arg(helper));
        return;
    }

    const QString unshare = QStandardPaths::findExecutable(QStringLiteral("unshare"));
    if (unshare.isEmpty()) {
        fail(QStringLiteral("The live image is missing unshare."));
        return;
    }

    QString program = unshare;
    QStringList arguments{QStringLiteral("--mount"), QStringLiteral("--propagation"),
                          QStringLiteral("private"), QStringLiteral("--"), helper};
    if (geteuid() != 0) {
        program = QStandardPaths::findExecutable(QStringLiteral("sudo"));
        if (program.isEmpty()) {
            fail(QStringLiteral("The live image is missing sudo."));
            return;
        }
        QStringList sudoArguments{QStringLiteral("-n"), QStringLiteral("--"), unshare};
        sudoArguments += arguments;
        arguments = sudoArguments;
    }

    m_request = request.serialize();
    setState(State::Starting);
    m_startTimeout.start(startTimeoutMs);
    m_process.start(program, arguments);
}

void InstallBackend::stop()
{
    m_startTimeout.stop();
    if (m_process.state() == QProcess::NotRunning)
        return;
    m_process.terminate();
    if (!m_process.waitForFinished(5000))
        m_process.kill();
}

void InstallBackend::setState(State state)
{
    if (m_state == state)
        return;
    m_state = state;
    emit stateChanged(state);
}

void InstallBackend::fail(const QString &message)
{
    if (m_done)
        return;
    m_done = true;
    m_lastError = message;
    m_startTimeout.stop();
    setState(State::Failed);
    emit finished(false, message);
}

void InstallBackend::consumeOutput()
{
    m_buffer += m_process.readAllStandardOutput();
    int newline = m_buffer.indexOf('\n');
    while (newline >= 0) {
        QString line = QString::fromUtf8(m_buffer.left(newline));
        m_buffer.remove(0, newline + 1);
        if (line.endsWith('\r'))
            line.chop(1);
        if (!line.isEmpty())
            processLine(line);
        newline = m_buffer.indexOf('\n');
    }
}

void InstallBackend::processLine(const QString &line)
{
    if (line.startsWith(QStringLiteral("SILEN_STAGE "))) {
        const auto fields = line.split(' ');
        if (fields.size() >= 4) {
            bool stageOk = false;
            bool totalOk = false;
            const int stage = fields.at(1).toInt(&stageOk);
            const int total = fields.at(2).toInt(&totalOk);
            if (stageOk && totalOk) {
                const QString label = fields.mid(3).join(' ');
                emit stageChanged(stage, total, label);
                return;
            }
        }
    }
    if (line == QStringLiteral("SILEN_VERIFIED")) {
        m_verified = true;
        emit systemVerified();
        return;
    }
    if (line.startsWith(QStringLiteral("SILEN_ERROR "))) {
        m_lastError = line.mid(12).trimmed();
        emit logLine(QStringLiteral("Error: ") + m_lastError);
        return;
    }
    m_lastLine = line;
    emit logLine(line);
}
