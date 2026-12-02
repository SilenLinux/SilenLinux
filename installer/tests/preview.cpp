// Render the real application pages without starting an installation backend.
#include "../src/Controller.h"
#include <QDir>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QTest>
#include <QElapsedTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QQuickItem>
#include <QSignalSpy>
#include <functional>
#include <stdexcept>

int main(int argc, char **argv) {
  QGuiApplication app(argc, argv);
  if (argc != 2)
    return 2; // output directory
  Controller controller;
  controller.setOnlineForTest(false);
  QQmlApplicationEngine engine;
  QSignalSpy qmlWarnings(&engine, &QQmlEngine::warnings);
  engine.setInitialProperties({{"installer", QVariant::fromValue(&controller)}});
  engine.load(QUrl("qrc:/qml/Main.qml"));
  if (engine.rootObjects().isEmpty())
    return 1;
  auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
  window->showNormal();
  if (!QTest::qWaitForWindowExposed(window))
    fprintf(stderr, "window did not become exposed\n");
  QElapsedTimer logTimer;
  logTimer.start();
  for (int i = 0; i < 1000; ++i) {
    emit controller.message(QString(150, 'x') + "\n");
    QCoreApplication::processEvents();
  }
  if (logTimer.elapsed() > 15000)
    throw std::runtime_error("collapsed log blocked the interface");
  QVariantList disks;
  QVariantMap available;
  available["name"] = "vda";
  available["path"] = "/dev/vda";
  available["serial"] = "TEST_DISK";
  available["diskseq"] = "7";
  available["label"] = "/dev/vda  ·  Test Disk  ·  32.0 GiB";
  available["model"] = "Test Disk";
  available["capacity"] = "32.0 GiB";
  available["available"] = true;
  QVariantMap blocked;
  blocked["name"] = "sdb";
  blocked["path"] = "/dev/sdb";
  blocked["serial"] = "LIVE_USB";
  blocked["diskseq"] = "8";
  blocked["label"] = "/dev/sdb  ·  Live USB  ·  16.0 GiB";
  blocked["available"] = false;
  blocked["live"] = true;
  blocked["model"] = "Live USB";
  blocked["capacity"] = "16.0 GiB";
  blocked["reason"] = "Live installation medium";
  disks << available << blocked;
  controller.setDisksForTest(disks);
  QDir out(argv[1]);
  if (!out.mkpath("."))
    return 1;
  auto *next = window->findChild<QObject *>("nextButton");
  auto editable = [&](const char *id, QString text) {
    window->findChild<QObject *>(id)->setProperty("text", text);
  };
  for (int page = 0; page <= 6; ++page) {
    window->setProperty("step", page);
    QTest::qWait(120);
    if (page == 0) {
      if (next->property("enabled").toBool())
        throw std::runtime_error("offline continuation enabled");
      auto *art = window->findChild<QObject *>("welcomeArt");
      if (!art || art->property("status").toInt() != 1)
        throw std::runtime_error("packaged welcome image failed to load");
    }
    if (page == 1) {
      auto *picker = window->findChild<QObject *>("zonePicker");
      QMetaObject::invokeMethod(picker, "click");
      QTest::qWait(100);
      editable("zoneSearch", "berlin");
      if (window->findChild<QObject *>("zoneList")->property("count").toInt() == 0)
        throw std::runtime_error("time zone search did not return Berlin");
      QMetaObject::invokeMethod(window->findChild<QObject *>("zoneSearch"), "accepted");
      if (window->property("timeZone").toString() != "Europe/Berlin")
        throw std::runtime_error("time zone was not selected");
    }
    if (page == 2) {
      if (next->property("enabled").toBool())
        throw std::runtime_error("blank account accepted");
      editable("full", "Silen Tester");
      editable("user", "observer");
      editable("host", "observatory");
      editable("password", "x");
      editable("again", "x");
      if (!window->property("errorText").toString().isEmpty())
        throw std::runtime_error("short password rejected");
      if (!next->property("enabled").toBool())
        throw std::runtime_error("short password did not enable continuation");
      auto *warning = window->findChild<QObject *>("passwordWarning");
      if (!warning || !warning->property("visible").toBool())
        throw std::runtime_error("short password warning missing");
      editable("password", "preview fixture");
      editable("again", "mismatch");
      if (next->property("enabled").toBool())
        throw std::runtime_error("password mismatch accepted");
      editable("again", "preview fixture");
      if (!next->property("enabled").toBool())
        throw std::runtime_error("valid account rejected");
      if (warning->property("visible").toBool())
        throw std::runtime_error("password warning persisted");
    }
    if (page == 3) {
      auto *list = window->findChild<QObject *>("diskList");
      auto *li = qobject_cast<QQuickItem *>(list);
      QList<QQuickItem *> choices;
      std::function<void(QQuickItem *)> collect = [&](QQuickItem *item) {
        if (item->inherits("QQuickRadioButton"))
          choices << item;
        for (auto *child : item->childItems())
          collect(child);
      };
      if (li)
        collect(li);
      if (choices.size() != 2)
        throw std::runtime_error("disk delegates were not created");
      if (choices[0]->property("enabled").toBool() != true ||
          choices[1]->property("enabled").toBool() != false)
        throw std::runtime_error("disk availability was not applied");
      if (!choices[0]->property("text").toString().contains("/dev/vda") ||
          !choices[0]->property("text").toString().contains("Test Disk") ||
          !choices[0]->property("text").toString().contains("32.0 GiB"))
        throw std::runtime_error("disk details missing");
      if (!choices[1]->property("text").toString().contains("Live installation medium"))
        throw std::runtime_error("unavailable disk reason missing");
      QMetaObject::invokeMethod(choices[0], "click");
      QTest::qWait(100);
      if (window->property("serial").toString() != "TEST_DISK")
        throw std::runtime_error("available disk could not be selected");
      if (!next->property("enabled").toBool())
        throw std::runtime_error("selection did not enable continuation");
      QMetaObject::invokeMethod(choices[1], "click");
      QTest::qWait(100);
      if (window->property("serial").toString() != "TEST_DISK")
        throw std::runtime_error("unavailable disk was selected");
    }
    if (page == 4) {
      if (window->findChild<QObject *>("confirm"))
        throw std::runtime_error("typed disk confirmation field still present");
      if (next->property("enabled").toBool())
        throw std::runtime_error("offline summary enabled installation");
      controller.setOnlineForTest(true);
      QTest::qWait(100);
      if (!next->property("enabled").toBool())
        throw std::runtime_error("online summary did not enable installation");
      QMetaObject::invokeMethod(window, "requestInstall");
      QTest::qWait(120);
      auto *dialog = window->findChild<QObject *>("confirmDialog");
      if (!dialog || !dialog->property("visible").toBool())
        throw std::runtime_error("confirmation dialog did not open");
      auto *path = window->findChild<QObject *>("dialogPath");
      auto *model = window->findChild<QObject *>("dialogModel");
      auto *capacity = window->findChild<QObject *>("dialogCapacity");
      auto *warning = window->findChild<QObject *>("dialogWarning");
      auto *cancel = window->findChild<QObject *>("cancelButton");
      auto *install = window->findChild<QObject *>("installButton");
      if (!path || path->property("text").toString() != "/dev/vda" ||
          !model || model->property("text").toString() != "Test Disk" ||
          !capacity || capacity->property("text").toString() != "32.0 GiB")
        throw std::runtime_error("confirmation dialog details missing");
      if (!warning || !warning->property("text").toString().contains("permanently erased") ||
          !warning->property("text").toString().contains("/dev/vda"))
        throw std::runtime_error("confirmation warning missing");
      if (!cancel || cancel->property("text").toString() != "Cancel" ||
          !install || install->property("text").toString() != "Install Silen Linux")
        throw std::runtime_error("confirmation buttons missing");
      if (!install->property("enabled").toBool())
        throw std::runtime_error("install button disabled for a valid target");
      if (!cancel->property("focus").toBool() || !cancel->property("activeFocus").toBool())
        throw std::runtime_error("cancel is not the default button");
      if (!window->grabWindow().save(out.filePath("confirm-dialog.png")))
        return 1;
      QMetaObject::invokeMethod(cancel, "click");
      QTest::qWait(120);
      if (dialog->property("visible").toBool())
        throw std::runtime_error("cancel did not close the dialog");
      if (window->property("step").toInt() != 4 || window->property("busy").toBool())
        throw std::runtime_error("cancel changed installation state");
      if (window->property("serial").toString() != "TEST_DISK")
        throw std::runtime_error("cancel changed the selected disk");
      QSignalSpy requested(&controller, &Controller::installRequested);
      controller.setInterceptInstallForTest(true);
      QMetaObject::invokeMethod(window, "requestInstall");
      QTest::qWait(120);
      if (!dialog->property("visible").toBool())
        throw std::runtime_error("confirmation dialog did not reopen");
      QMetaObject::invokeMethod(install, "click");
      QTest::qWait(120);
      if (requested.count() != 1)
        throw std::runtime_error("install button did not request installation");
      const QVariantMap request = requested.takeFirst().at(0).toMap();
      if (request.value("serial").toString() != "TEST_DISK" ||
          request.value("disk").toString() != "vda" ||
          request.value("diskseq").toString() != "7" ||
          request.value("user").toString() != "observer" ||
          request.value("host").toString() != "observatory")
        throw std::runtime_error("install request did not match the form");
      if (window->property("step").toInt() != 5 || !window->property("busy").toBool())
        throw std::runtime_error("install request did not enter progress");
      controller.receiveBackendLineForTest(R"(@@SILEN_PROGRESS@@ {"stage":"Installing packages","completed":607,"total":607})");
      QTest::qWait(100);
      auto *count = window->findChild<QObject *>("packageCount");
      if (!count || count->property("text").toString() != "607 / 607 packages")
        throw std::runtime_error("measured package count was not shown");
      auto *percent = window->findChild<QObject *>("progressPercent");
      if (!percent || percent->property("text").toString() != "100%")
        throw std::runtime_error("measured percentage was not shown");
      controller.receiveBackendLineForTest(R"(@@SILEN_PROGRESS@@ {"stage":"Installing packages","completed":218,"total":607})");
      QTest::qWait(100);
      if (percent->property("text").toString() != "35%")
        throw std::runtime_error("stage percentage was not calculated");
      if (!window->grabWindow().save(out.filePath("progress-packages.png")))
        return 1;
      controller.receiveBackendLineForTest(R"(@@SILEN_PROGRESS@@ {"stage":"Creating the administrator account","completed":null,"total":null})");
      if (count->property("visible").toBool() || percent->property("visible").toBool() ||
          !window->findChild<QObject *>("installProgress")->property("indeterminate").toBool())
        throw std::runtime_error("package counter persisted into account creation");
      emit controller.completed(false);
      if (window->property("step").toInt() != 6 || window->property("busy").toBool() ||
          window->property("success").toBool())
        throw std::runtime_error("failure did not update the completion page");
      QTest::qWait(100);
      if (!window->grabWindow().save(out.filePath("completion-failed.png")))
        return 1;
      emit controller.completed(true);
      if (!window->property("success").toBool())
        throw std::runtime_error("success did not update the completion page");
      emit controller.rebootFailed();
      if (window->property("failureMessage").toString().isEmpty())
        throw std::runtime_error("reboot refusal did not update the completion page");
      window->setProperty("failureMessage", "");
      window->setProperty("step", 4);
    }
    if (!window->grabWindow().save(
            out.filePath(QString("page-%1.png").arg(page + 1))))
      return 1;
  }
  window->resize(520, 380);
  for (int page = 0; page <= 6; ++page) {
    window->setProperty("step", page);
    QTest::qWait(100);
    if (!window->grabWindow().save(out.filePath(QString("compact-%1.png").arg(page + 1))))
      return 1;
  }
  if (!qmlWarnings.isEmpty())
    throw std::runtime_error("QML emitted runtime warnings");
  return 0;
}
