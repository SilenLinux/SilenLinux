#include "Controller.h"
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QLocale>
#include <QNetworkInformation>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QTimeZone>
#include <QTimer>
#include <QXmlStreamReader>
#include <algorithm>
#include <pwd.h>

namespace {
constexpr auto kUserAgent = "Silen-Installer/0.1";
constexpr auto kRepositoryUrl =
    "https://dl.fedoraproject.org/pub/fedora/linux/releases/45/"
    "Everything/x86_64/os/repodata/repomd.xml";
constexpr auto kInternetUrl = "https://fedoraproject.org/static/hotspot.txt";
constexpr int kRequestTimeoutMs = 12000;
constexpr int kAuthorizationTimeoutMs = 120000;
constexpr int kProgressTimeoutMs = 600000;
constexpr auto kProgressPrefix = "@@SILEN_PROGRESS@@";
constexpr qsizetype kProgressPrefixLength =
    static_cast<qsizetype>(sizeof("@@SILEN_PROGRESS@@") - 1);

QNetworkRequest requestFor(const char *url) {
  QNetworkRequest request{QUrl(QString::fromLatin1(url))};
  request.setHeader(QNetworkRequest::UserAgentHeader,
                    QString::fromLatin1(kUserAgent));
  request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                       QNetworkRequest::NoLessSafeRedirectPolicy);
  request.setTransferTimeout(kRequestTimeoutMs);
  return request;
}

void abortAfterTimeout(QNetworkReply *reply) {
  QTimer::singleShot(kRequestTimeoutMs + 3000, reply, [reply] {
    if (reply->isRunning())
      reply->abort();
  });
}
} // namespace

Controller::Controller() {
  connect(&discovery, &QProcess::finished, this, [this](int code) {
    devices = code == 0
                  ? QJsonDocument::fromJson(discovery.readAllStandardOutput())
                        .toVariant()
                        .toList()
                  : QVariantList{};
    emit disksChanged();
  });
  backend.setProcessChannelMode(QProcess::MergedChannels);
  connect(&backend, &QProcess::readyReadStandardOutput, this, [this] {
    consumeBackendOutput();
    authorizationTimer->stop();
    progressTimer->start(kProgressTimeoutMs);
  });
  connect(&backend, &QProcess::finished, this,
          [this](int code, QProcess::ExitStatus status) {
            authorizationTimer->stop();
            progressTimer->stop();
            consumeBackendOutput();
            if (!backendBuffer.isEmpty()) {
              emit message(QString::fromUtf8(backendBuffer));
              backendBuffer.clear();
            }
            reportInstall(code == 0 && status == QProcess::NormalExit);
          });
  connect(&backend, &QProcess::errorOccurred, this, [this](auto error) {
    if (error == QProcess::FailedToStart) {
      authorizationTimer->stop();
      progressTimer->stop();
      emit message("Installation stopped: could not start the privileged "
                   "installer: " + backend.errorString() + "\n");
      reportInstall(false);
    }
  });

  authorizationTimer = new QTimer(this);
  authorizationTimer->setSingleShot(true);
  connect(authorizationTimer, &QTimer::timeout, this, [this] {
    progressInfo = QStringLiteral("Complete or cancel the live authorization prompt.");
    emit progressChanged();
  });
  progressTimer = new QTimer(this);
  progressTimer->setSingleShot(true);
  connect(progressTimer, &QTimer::timeout, this, [this] {
    progressInfo = QStringLiteral("Still waiting for the installer. See /var/log/silen-install.log for details.");
    emit progressChanged();
  });
  connect(&rebootRequest, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
    if (error == QProcess::FailedToStart)
      emit rebootFailed();
  });
  connect(&rebootRequest, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
    if (code != 0 || status != QProcess::NormalExit)
      emit rebootFailed();
  });

  auto *timer = new QTimer(this);
  connect(timer, &QTimer::timeout, this, &Controller::refresh);
  timer->start(30000);

  if (QNetworkInformation::loadDefaultBackend()) {
    if (auto *information = QNetworkInformation::instance()) {
      connect(information, &QNetworkInformation::reachabilityChanged, this,
              [this](QNetworkInformation::Reachability reachability) {
                if (reachability ==
                    QNetworkInformation::Reachability::Disconnected) {
                  if (activeReply && activeReply->isRunning())
                    activeReply->abort();
                  if (!pending && !hasLocalLink())
                    finish(ConnectivityState::NoNetwork,
                           "The network connection was lost.");
                  return;
                }
                QTimer::singleShot(750, this, &Controller::refresh);
              });
    }
  }
  refresh();
}

QString Controller::connectivityMessage() const {
  switch (state) {
  case ConnectivityState::NoNetwork:
    return "No network connection. Connect to Wi-Fi or Ethernet, then refresh.";
  case ConnectivityState::LocalNetwork:
    return "A local network connection is available, but internet access is "
           "not. Complete any network sign-in page, then refresh.";
  case ConnectivityState::RepositoryUnavailable:
    return "Internet access works, but the Fedora 45 installation repository "
           "is unavailable. Check firewall, proxy or DNS settings, then "
           "retry.";
  case ConnectivityState::Online:
    return "The Silen Linux installation repositories are reachable.";
  }
  return {};
}

QStringList Controller::zones() const {
  QStringList list;
  for (const auto &id : QTimeZone::availableTimeZoneIds())
    list.append(QString::fromUtf8(id));
  return list;
}

QVariantList Controller::timeZones() const {
  static const QVariantList list = [] {
    QVariantList result;
    for (const auto &id : QTimeZone::availableTimeZoneIds()) {
      const QTimeZone zone(id);
      if (!zone.isValid())
        continue;
      const QString identifier = QString::fromUtf8(id);
      QStringList parts = identifier.split('/');
      const QString city = parts.takeLast().replace('_', ' ');
      const QString country = zone.territory() != QLocale::AnyTerritory
                                  ? QLocale::territoryToString(zone.territory())
                                  : QString();
      const QString label = identifier == "UTC"
                                ? QStringLiteral("Coordinated Universal Time (UTC)")
                                : country.isEmpty() ? city : QString("%1, %2").arg(city, country);
      result.append(QVariantMap{{QStringLiteral("id"), identifier},
                                  {QStringLiteral("label"), label}});
    }
    std::sort(result.begin(), result.end(),
              [](const QVariant &left, const QVariant &right) {
                return left.toMap()
                           .value("label")
                           .toString()
                           .localeAwareCompare(right.toMap()
                                                   .value("label")
                                                   .toString()) < 0;
              });
    return result;
  }();
  return list;
}

QVariantList Controller::languages() const {
  static const QVariantList list = {
      QVariantMap{{QStringLiteral("code"), QStringLiteral("en")},
                  {QStringLiteral("label"), QStringLiteral("English")},
                  {QStringLiteral("locale"), QStringLiteral("en_US.UTF-8")},
                  {QStringLiteral("layout"), QStringLiteral("us")}},
      QVariantMap{{QStringLiteral("code"), QStringLiteral("de")},
                  {QStringLiteral("label"), QStringLiteral("Deutsch")},
                  {QStringLiteral("locale"), QStringLiteral("de_DE.UTF-8")},
                  {QStringLiteral("layout"), QStringLiteral("de")}},
      QVariantMap{{QStringLiteral("code"), QStringLiteral("fr")},
                  {QStringLiteral("label"), QStringLiteral("Français")},
                  {QStringLiteral("locale"), QStringLiteral("fr_FR.UTF-8")},
                  {QStringLiteral("layout"), QStringLiteral("fr")}},
  };
  return list;
}

bool Controller::hasLocalLink() {
  for (const auto &interface : QNetworkInterface::allInterfaces()) {
    const auto flags = interface.flags();
    if ((flags & QNetworkInterface::IsUp) &&
        (flags & QNetworkInterface::IsRunning) &&
        !(flags & QNetworkInterface::IsLoopBack))
      return true;
  }
  return false;
}

bool Controller::isRepomd(const QByteArray &data) {
  QXmlStreamReader xml(data);
  return xml.readNextStartElement() && xml.name() == u"repomd" &&
         xml.namespaceUri() == u"http://linux.duke.edu/metadata/repo";
}

QString Controller::replyError(const QNetworkReply *reply, int status,
                               const QString &target) {
  if (status >= 400)
    return QString("%1 returned HTTP %2.").arg(target).arg(status);
  switch (reply->error()) {
  case QNetworkReply::NoError:
    return QString("%1 returned an unexpected response.").arg(target);
  case QNetworkReply::HostNotFoundError:
    return QString("DNS lookup failed for %1.").arg(reply->url().host());
  case QNetworkReply::TimeoutError:
    return QString("%1 timed out.").arg(target);
  case QNetworkReply::SslHandshakeFailedError:
    return QString("TLS verification failed for %1: %2")
        .arg(reply->url().host(), reply->errorString());
  case QNetworkReply::OperationCanceledError:
    return QString("%1 was cancelled.").arg(target);
  default:
    return QString("%1: %2").arg(target, reply->errorString());
  }
}

void Controller::refresh() {
  if (pending)
    return;
  pending = true;
  emit connectivityChanged();
  checkRepository();
}

void Controller::checkRepository() {
  auto *reply = network.get(requestFor(kRepositoryUrl));
  activeReply = reply;
  abortAfterTimeout(reply);
  connect(reply, &QNetworkReply::finished, this, [this, reply] {
    const int status =
        reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QByteArray body = reply->readAll();
    const bool reachable = reply->error() == QNetworkReply::NoError &&
                           status >= 200 && status < 300 && isRepomd(body);
    const QString error =
        reachable
            ? QString()
            : replyError(reply, status, "installation repository");
    activeReply.clear();
    reply->deleteLater();
    if (reachable)
      finish(ConnectivityState::Online);
    else
      checkInternet(error);
  });
}

void Controller::checkInternet(const QString &repositoryError) {
  auto *reply = network.get(requestFor(kInternetUrl));
  activeReply = reply;
  abortAfterTimeout(reply);
  connect(reply, &QNetworkReply::finished, this,
          [this, reply, repositoryError] {
            const int status =
                reply->attribute(QNetworkRequest::HttpStatusCodeAttribute)
                    .toInt();
            const QByteArray body = reply->readAll();
            const bool reachable = reply->error() == QNetworkReply::NoError &&
                                   status >= 200 && status < 300 &&
                                   body.trimmed() == "OK";
            const QString error =
                reachable ? QString()
                          : replyError(reply, status, "internet check");
            activeReply.clear();
            reply->deleteLater();
            if (reachable)
              finish(ConnectivityState::RepositoryUnavailable,
                     repositoryError);
            else if (hasLocalLink())
              finish(ConnectivityState::LocalNetwork, error);
            else
              finish(ConnectivityState::NoNetwork, error);
          });
}

void Controller::finish(ConnectivityState next, const QString &reason) {
#ifdef SILEN_UI_TESTS
  if (testOnlineOverride)
    return;
#endif
  pending = false;
  state = next;
  detail = reason;
  emit connectivityChanged();
}

void Controller::setLayout(QString layout) {
  if (QStringList{"us", "de", "fr"}.contains(layout) &&
      qEnvironmentVariable("XDG_CURRENT_DESKTOP") == "instantwm")
    QProcess::startDetached("/usr/bin/instantwmctl",
                            {"keyboard", "set", layout});
}

void Controller::scan() {
  if (discovery.state() == QProcess::NotRunning)
    discovery.start("/usr/bin/python3", {"-I", "/usr/libexec/silen/target.py"});
}

void Controller::networkSetup() {
  QProcess::startDetached("/usr/bin/foot", {"nmtui"});
}

QString Controller::accountError(QString full, QString user, QString host,
                                 QString pass, QString confirm) const {
  if (!QRegularExpression("^[\\p{L}\\p{N} .'-]{1,64}$")
           .match(full)
           .hasMatch() ||
      full.trimmed().isEmpty())
    return "Enter a full name.";
  if (!QRegularExpression("^[a-z][a-z0-9_]{0,30}$").match(user).hasMatch() ||
      getpwnam(user.toUtf8()))
    return "Choose an unused lowercase username.";
  if (!QRegularExpression("^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")
           .match(host)
           .hasMatch())
    return "Enter a valid hostname.";
  if (pass.isEmpty() || pass.toUtf8().size() > 511 ||
      pass.contains(QRegularExpression("[\\x00-\\x1f\\x7f]")))
    return "Use 1 to 511 UTF-8 bytes and avoid control characters.";
  return pass == confirm ? QString() : QString("The passwords must match.");
}

void Controller::reportInstall(bool success) {
  if (installReported)
    return;
  installReported = true;
  authorizationTimer->stop();
  progressTimer->stop();
  completedPackages = totalPackages = 0;
  progressInfo.clear();
  if (success) {
    stage = QStringLiteral("Installation complete");
  } else {
    stage = QStringLiteral("Installation failed");
  }
  emit progressChanged();
  emit completed(success);
}

void Controller::consumeBackendOutput() {
  backendBuffer.append(backend.readAllStandardOutput());
  qsizetype newline = -1;
  while ((newline = backendBuffer.indexOf('\n')) >= 0) {
    const QByteArray line = backendBuffer.left(newline + 1);
    backendBuffer.remove(0, newline + 1);
    handleBackendLine(line);
  }
}

void Controller::handleBackendLine(const QByteArray &line) {
  const QString text = QString::fromUtf8(line);
  if (!text.startsWith(QString::fromLatin1(kProgressPrefix))) {
    emit message(text);
    return;
  }
  const QByteArray payload = line.mid(kProgressPrefixLength).trimmed();
  QJsonParseError error;
  const QJsonDocument document = QJsonDocument::fromJson(payload, &error);
  if (error.error != QJsonParseError::NoError || !document.isObject())
    return;
  const QJsonObject object = document.object();
  const QString nextStage = object.value("stage").toString(stage);
  const int total = qMax(0, object.value("total").toInt());
  const int done = qBound(0, object.value("completed").toInt(), total);
  if (done == completedPackages && total == totalPackages &&
      nextStage == stage && progressInfo.isEmpty())
    return;
  completedPackages = done;
  totalPackages = total;
  stage = nextStage;
  progressInfo.clear();
  emit progressChanged();
}

void Controller::reboot() {
  if (backend.state() != QProcess::NotRunning ||
      rebootRequest.state() != QProcess::NotRunning) {
    emit rebootFailed();
    return;
  }
  rebootRequest.start("/usr/bin/systemctl", {"reboot"});
}

void Controller::install(QVariantMap request) {
#ifdef SILEN_UI_TESTS
  if (interceptInstall) {
    emit installRequested(request);
    return;
  }
#endif
  if (backend.state() != QProcess::NotRunning)
    return;
  installReported = false;
  backendBuffer.clear();
  completedPackages = totalPackages = 0;
  stage = QStringLiteral("Waiting for authorization");
  progressInfo.clear();
  emit progressChanged();
  authorizationTimer->stop();
  progressTimer->stop();
  if (!online()) {
    emit message("Installation stopped: the installation repository is not "
                 "reachable. Check the network connection and retry.\n");
    reportInstall(false);
    return;
  }
  if (request.value("serial").toString().isEmpty() ||
      request.value("disk").toString().isEmpty() ||
      request.value("diskseq").toString().isEmpty()) {
    emit message("Installation stopped: select a disk before installing.\n");
    reportInstall(false);
    return;
  }
  authorizationTimer->start(kAuthorizationTimeoutMs);
  backend.start("/usr/bin/pkexec", {"/usr/libexec/silen/install.py"});
  backend.write(
      QJsonDocument::fromVariant(request).toJson(QJsonDocument::Compact) +
      "\n");
  backend.closeWriteChannel();
}
