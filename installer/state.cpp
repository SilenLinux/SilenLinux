#include "state.h"

#include <QRegularExpression>

QString DiskInfo::displayName() const
{
    const QString maker = vendor.trimmed();
    const QString name = model.trimmed();
    if (maker.isEmpty() && name.isEmpty())
        return path;
    if (maker.isEmpty())
        return name;
    if (name.isEmpty() || name == maker)
        return maker;
    return maker + QStringLiteral(" ") + name;
}

QString DiskInfo::capacity() const
{
    return formatBytes(bytes);
}

const DiskInfo *InstallerState::selectedDisk() const
{
    for (const auto &disk : disks) {
        if (disk.path == diskPath && disk.sequence == diskSequence)
            return &disk;
    }
    return nullptr;
}

void InstallerState::selectDisk(const DiskInfo &disk)
{
    diskPath = disk.path;
    diskSequence = disk.sequence;
}

void InstallerState::clearSelection()
{
    diskPath.clear();
    diskSequence.clear();
}

void InstallerState::clearSecrets()
{
    password.fill(QChar('\0'));
    passwordConfirm.fill(QChar('\0'));
    password.clear();
    passwordConfirm.clear();
}

QString validateUsername(const QString &username)
{
    static const QRegularExpression pattern(QStringLiteral("^[a-z_][a-z0-9_-]{0,30}$"));
    if (username.isEmpty())
        return QStringLiteral("Enter a username.");
    if (!pattern.match(username).hasMatch())
        return QStringLiteral("Use lowercase letters, digits, underscores and hyphens. Start with a letter or underscore.");
    if (username == QStringLiteral("root") || username == QStringLiteral("silen") ||
        username == QStringLiteral("flatpak") || username == QStringLiteral("polkitd") ||
        username == QStringLiteral("silen-admin"))
        return QStringLiteral("That username is reserved by the system.");
    return {};
}

QString validateHostname(const QString &hostname)
{
    static const QRegularExpression pattern(
        QStringLiteral("^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$"));
    if (hostname.isEmpty())
        return QStringLiteral("Enter a hostname.");
    if (!pattern.match(hostname).hasMatch())
        return QStringLiteral("Use letters, digits and hyphens. Do not start or end with a hyphen.");
    return {};
}

QString validatePassword(const QString &password, const QString &confirm)
{
    const auto secret = password.toUtf8();
    if (secret.isEmpty())
        return QStringLiteral("Enter a password.");
    if (secret.size() > 256)
        return QStringLiteral("The password is too long.");
    if (secret.contains(':') || secret.contains('\n') || secret.contains('\r') || secret.contains('\0'))
        return QStringLiteral("The password contains a character the installer cannot store.");
    if (password != confirm)
        return QStringLiteral("The two passwords do not match.");
    return {};
}

QString formatBytes(quint64 bytes)
{
    constexpr double gib = 1024.0 * 1024.0 * 1024.0;
    if (bytes >= quint64(gib))
        return QStringLiteral("%1 GiB").arg(bytes / gib, 0, 'f', 1);
    constexpr double mib = 1024.0 * 1024.0;
    return QStringLiteral("%1 MiB").arg(bytes / mib, 0, 'f', 0);
}
