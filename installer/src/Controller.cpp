#include "Controller.h"
#include <QFile>
#include <QJsonDocument>
#include <QNetworkInformation>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QTimeZone>
#include <QTimer>
#include <QXmlStreamReader>
#include <pwd.h>

namespace {
constexpr auto kUserAgent = "Silen-Installer/0.1";
constexpr auto kRepositoryUrl =
    "https://dl.fedoraproject.org/pub/fedora/linux/releases/45/"
    "Everything/x86_64/os/repodata/repomd.xml";
constexpr auto kInternetUrl = "https://fedoraproject.org/static/hotspot.txt";
constexpr int kRequestTimeoutMs = 12000;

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
    emit message(QString::fromUtf8(backend.readAllStandardOutput()));
  });
  connect(&backend, &QProcess::finished, this,
          [this](int code, QProcess::ExitStatus status) {
            emit completed(code == 0 && status == QProcess::NormalExit);
          });
  connect(&backend, &QProcess::errorOccurred, this, [this](auto error) {
    if (error == QProcess::FailedToStart) {
      emit message(backend.errorString());
      emit completed(false);
    }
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

bool Controller::validationGuest() const {
  QFile dmi("/sys/class/dmi/id/product_name");
  return dmi.open(QIODevice::ReadOnly) &&
         dmi.readAll().trimmed() == "Silen Installer Validation";
}

QStringList Controller::zones() const {
  QStringList list;
  for (const auto &id : QTimeZone::availableTimeZoneIds())
    list.append(QString::fromUtf8(id));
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
  if (pass.size() < 10 || pass.size() > 128 ||
      pass.contains(QRegularExpression("[\\x00-\\x1f]")))
    return "Use 10 to 128 printable characters for the password.";
  return pass == confirm ? QString() : QString("The passwords must match.");
}

void Controller::install(QVariantMap request) {
  if (!validationGuest()) {
    emit message("Installation is disabled on physical hardware until "
                 "validation is complete.\n");
    emit completed(false);
    return;
  }
  if (!online()) {
    emit message("The installation repository is not reachable. Check the "
                 "network connection and retry.\n");
    emit completed(false);
    return;
  }
  if (backend.state() != QProcess::NotRunning) {
    emit message("An installation is already running.\n");
    emit completed(false);
    return;
  }
  if (request.value("serial").toString().isEmpty() ||
      request.value("serial") != request.value("confirm")) {
    emit message("The disk confirmation does not match the selected disk.\n");
    emit completed(false);
    return;
  }
  backend.start("/usr/bin/pkexec", {"/usr/libexec/silen/install.py"});
  backend.write(
      QJsonDocument::fromVariant(request).toJson(QJsonDocument::Compact) +
      "\n");
  backend.closeWriteChannel();
}
