#include "Controller.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QScreen>
int main(int argc, char **argv) {
  QGuiApplication app(argc, argv);
  app.setApplicationName("Silen Installer");
  app.setApplicationDisplayName("Silen Installer");
  app.setApplicationVersion("0.1");
  app.setDesktopFileName("silen-installer");
  Controller controller;
  QQmlApplicationEngine engine;
  engine.setInitialProperties({{"installer", QVariant::fromValue(&controller)}});
  engine.load(QUrl("qrc:/qml/Main.qml"));
  if (engine.rootObjects().isEmpty())
    return 1;
  auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
  if (!window)
    return 1;
  if (auto *screen = window->screen()) {
    const QRect area = screen->availableGeometry();
    window->resize(qMax(window->minimumWidth(), qMin(window->width(), area.width() - 24)),
                   qMax(window->minimumHeight(), qMin(window->height(), area.height() - 48)));
    window->setPosition(area.center() - QPoint(window->width() / 2, window->height() / 2));
  }
  window->showNormal();
  return app.exec();
}
