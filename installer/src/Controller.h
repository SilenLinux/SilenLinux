#pragma once
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

class QNetworkReply;
class QTimer;

class Controller final : public QObject {
  Q_OBJECT
  Q_PROPERTY(bool online READ online NOTIFY connectivityChanged)
  Q_PROPERTY(bool checking READ checking NOTIFY connectivityChanged)
  Q_PROPERTY(int connectivityState READ connectivityState NOTIFY connectivityChanged)
  Q_PROPERTY(QString connectivityMessage READ connectivityMessage NOTIFY connectivityChanged)
  Q_PROPERTY(QString connectivityDetail READ connectivityDetail NOTIFY connectivityChanged)
  Q_PROPERTY(QStringList zones READ zones CONSTANT)
  Q_PROPERTY(QVariantList timeZones READ timeZones CONSTANT)
  Q_PROPERTY(QVariantList languages READ languages CONSTANT)
  Q_PROPERTY(QString progressStage READ progressStage NOTIFY progressChanged)
  Q_PROPERTY(int progressCompleted READ progressCompleted NOTIFY progressChanged)
  Q_PROPERTY(int progressTotal READ progressTotal NOTIFY progressChanged)
  Q_PROPERTY(QString progressDetail READ progressDetail NOTIFY progressChanged)
  Q_PROPERTY(QVariantList disks READ disks NOTIFY disksChanged)
public:
  enum class ConnectivityState {
    NoNetwork,
    LocalNetwork,
    RepositoryUnavailable,
    Online
  };
  Q_ENUM(ConnectivityState)

  Controller();
  bool online() const { return state == ConnectivityState::Online; }
  bool checking() const { return pending; }
  int connectivityState() const { return static_cast<int>(state); }
  QString connectivityMessage() const;
  QString connectivityDetail() const { return detail; }
  QStringList zones() const;
  QVariantList timeZones() const;
  QVariantList languages() const;
  QString progressStage() const { return stage; }
  int progressCompleted() const { return completedPackages; }
  int progressTotal() const { return totalPackages; }
  QString progressDetail() const { return progressInfo; }
  QVariantList disks() const { return devices; }
  Q_INVOKABLE void refresh();
  Q_INVOKABLE void scan();
  Q_INVOKABLE void setLayout(QString layout);
  Q_INVOKABLE void networkSetup();
  Q_INVOKABLE QString accountError(QString full, QString user, QString host,
                                   QString pass, QString confirm) const;
  Q_INVOKABLE void install(QVariantMap settings);
  Q_INVOKABLE void reboot();
#ifdef SILEN_UI_TESTS
  void setDisksForTest(const QVariantList &list) {
    devices = list;
    emit disksChanged();
  }
  void setOnlineForTest(bool value) {
    testOnlineOverride = true;
    state = value ? ConnectivityState::Online : ConnectivityState::NoNetwork;
    pending = false;
    emit connectivityChanged();
  }
  void setInterceptInstallForTest(bool value) { interceptInstall = value; }
  void receiveBackendLineForTest(const QByteArray &line) { handleBackendLine(line); }
#endif
signals:
  void connectivityChanged();
  void disksChanged();
  void message(QString line);
  void completed(bool success);
  void installRequested(QVariantMap request);
  void progressChanged();
  void rebootFailed();

private:
  void finish(ConnectivityState next, const QString &reason = {});
  void checkRepository();
  void checkInternet(const QString &repositoryError);
  void reportInstall(bool success);
  void consumeBackendOutput();
  void handleBackendLine(const QByteArray &line);
  static bool hasLocalLink();
  static bool isRepomd(const QByteArray &data);
  static QString replyError(const QNetworkReply *reply, int status,
                            const QString &target);

  ConnectivityState state = ConnectivityState::NoNetwork;
  bool pending = false;
  bool installReported = false;
  QString detail;
  QString stage = QStringLiteral("Waiting for authorization");
  QString progressInfo;
  int completedPackages = 0;
  int totalPackages = 0;
  QByteArray backendBuffer;
  QNetworkAccessManager network;
  QPointer<QNetworkReply> activeReply;
  QVariantList devices;
  QProcess backend, discovery, rebootRequest;
  QTimer *authorizationTimer = nullptr;
  QTimer *progressTimer = nullptr;
#ifdef SILEN_UI_TESTS
  bool interceptInstall = false;
  bool testOnlineOverride = false;
#endif
};
