#include "Controller.h"
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
int main(int argc, char **argv) {
  QGuiApplication app(argc, argv);
  app.setApplicationName("Silen Installer");
  app.setApplicationDisplayName("Silen Installer");
  app.setApplicationVersion("0.1");
  app.setDesktopFileName("silen-installer");
  Controller controller;
  QQmlApplicationEngine engine;
  engine.rootContext()->setContextProperty("installer", &controller);
  QString artwork = "/usr/share/plymouth/themes/silen/splash.png";
  if (!QFileInfo::exists(artwork))
    artwork = QFileInfo("branding/plymouth/splash.png").absoluteFilePath();
  engine.rootContext()->setContextProperty("splashArtwork",
                                           QUrl::fromLocalFile(artwork));
  engine.load(QUrl("qrc:/qml/Main.qml"));
  return engine.rootObjects().isEmpty() ? 1 : app.exec();
}
