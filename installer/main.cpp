#include "window.h"

#include <QApplication>
#include <QIcon>

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("Silen Installer"));
    app.setApplicationVersion(QStringLiteral("1.0"));
    app.setDesktopFileName(QStringLiteral("silen-installer"));
    app.setWindowIcon(QIcon(QStringLiteral(":/artwork/installer-pic.png")));

    MainWindow window;
    window.show();
    return app.exec();
}
