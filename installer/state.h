#pragma once

#include <QList>
#include <QString>

struct PartitionInfo {
    QString path;
    QString size;
    QString type;
    QString mountpoint;
};

struct DiskInfo {
    QString path;
    QString sequence;
    quint64 bytes = 0;
    QString vendor;
    QString model;
    bool eligible = false;
    QString status;
    QList<PartitionInfo> partitions;

    QString displayName() const;
    QString capacity() const;
};

struct InstallerState {
    QString language;
    QString locale;
    QString keyboard;
    QString keyboardVariant;
    QString keyboardName;
    QString timezone;

    QList<DiskInfo> disks;
    QString diskPath;
    QString diskSequence;

    QString username;
    QString hostname = QStringLiteral("silen");
    QString password;
    QString passwordConfirm;

    QString confirmation;
    // Edition detected from the image metadata.
    QString profile;
    // Hyprland only: "end4" or "fresh". Other editions send "image".
    QString desktopConfig;

    const DiskInfo *selectedDisk() const;
    void selectDisk(const DiskInfo &disk);
    void clearSelection();
    void clearSecrets();
};

QString validateUsername(const QString &username);
QString validateHostname(const QString &hostname);
QString validatePassword(const QString &password, const QString &confirm);
QString formatBytes(quint64 bytes);
