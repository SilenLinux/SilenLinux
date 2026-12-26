#pragma once

#include "state.h"

#include <QByteArray>
#include <QList>
#include <QObject>
#include <QProcess>
#include <QString>
#include <QTimer>

struct InstallRequest {
    QString disk;
    QString sequence;
    QString confirmation;
    QString username;
    QString hostname;
    QString keyboard;
    QString keyboardVariant;
    QString language;
    QString locale;
    QString timezone;
    QString password;
    QString desktop;

    QByteArray serialize() const;
};

QString installerHelperPath();

class DiskScanner : public QObject {
    Q_OBJECT
public:
    explicit DiskScanner(QObject *parent = nullptr);

    bool busy() const;
    void scan();

signals:
    void finished(const QList<DiskInfo> &disks, const QString &error);

private:
    void complete(const QList<DiskInfo> &disks, const QString &error);
    static QList<DiskInfo> parse(const QByteArray &data);

    QProcess m_process;
    QTimer m_timeout;
    bool m_busy = false;
};

class InstallBackend : public QObject {
    Q_OBJECT
public:
    enum class State { Idle, Starting, Running, Succeeded, Failed };
    Q_ENUM(State)

    explicit InstallBackend(QObject *parent = nullptr);
    ~InstallBackend() override;

    State state() const;
    bool busy() const;
    bool verified() const;
    const QString &lastError() const;

    void start(const InstallRequest &request);
    void stop();

signals:
    void logLine(const QString &line);
    void stageChanged(int stage, int total, const QString &label);
    void stateChanged(InstallBackend::State state);
    void systemVerified();
    void finished(bool success, const QString &message);

private:
    void setState(State state);
    void fail(const QString &message);
    void consumeOutput();
    void processLine(const QString &line);

    QProcess m_process;
    QTimer m_startTimeout;
    QByteArray m_buffer;
    QByteArray m_request;
    QString m_lastError;
    QString m_lastLine;
    State m_state = State::Idle;
    bool m_verified = false;
    bool m_done = false;
};
