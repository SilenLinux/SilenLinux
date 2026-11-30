// Render the real application pages without starting an installation backend.
#include "../src/Controller.h"
#include <QDir>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTest>
#include <stdexcept>

int main(int argc, char **argv) {
  QGuiApplication app(argc, argv);
  if (argc != 3)
    return 2; // output directory, source branding PNG
  Controller controller;
  QQmlApplicationEngine engine;
  engine.rootContext()->setContextProperty("installer", &controller);
  engine.rootContext()->setContextProperty(
      "splashArtwork",
      QUrl::fromLocalFile(QFileInfo(argv[2]).absoluteFilePath()));
  engine.load(QUrl("qrc:/qml/Main.qml"));
  if (engine.rootObjects().isEmpty())
    return 1;
  auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
  QDir out(argv[1]);
  if (!out.mkpath("."))
    return 1;
  auto *next = window->findChild<QObject *>("nextButton");
  auto editable = [&](const char *id, QString text) {
    window->findChild<QObject *>(id)->setProperty("text", text);
  };
  for (int page = 0; page <= 5; ++page) {
    window->setProperty("step", page);
    QTest::qWait(120);
    if (page == 1 && !controller.online() && next->property("enabled").toBool())
      throw std::runtime_error("offline continuation enabled");
    if (page == 3) {
      if (next->property("enabled").toBool())
        throw std::runtime_error("blank account accepted");
      editable("full", "Silen Tester");
      editable("user", "observer");
      editable("host", "observatory");
      editable("password", "preview fixture");
      editable("again", "mismatch");
      if (next->property("enabled").toBool())
        throw std::runtime_error("password mismatch accepted");
      editable("again", "preview fixture");
      if (!next->property("enabled").toBool())
        throw std::runtime_error("valid account rejected");
    }
    if ((page == 4 || page == 5) && next->property("enabled").toBool())
      throw std::runtime_error("installation allowed without disk and consent");
    if (!window->grabWindow().save(
            out.filePath(QString("page-%1.png").arg(page + 1))))
      return 1;
  }
  return 0;
}
