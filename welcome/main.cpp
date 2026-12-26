#include <QApplication>
#include <QDesktopServices>
#include <QDialog>
#include <QDir>
#include <QFile>
#include <QHBoxLayout>
#include <QLabel>
#include <QPushButton>
#include <QScreen>
#include <QScrollArea>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QVBoxLayout>

class Welcome : public QDialog {
public:
    explicit Welcome(QWidget *parent = nullptr) : QDialog(parent) {
        setWindowTitle("Silen Welcome");
        setWindowIcon(QIcon(":/artwork/org.silenlinux.Welcome.png"));
        resize(QSize(510, 225).boundedTo(screen()->availableGeometry().size() - QSize(40, 40)));
        setStyleSheet(
            "QDialog, QScrollArea, QWidget#message { background: #101014; }"
            "QLabel { color: #e8e8e8; font: 15px 'Noto Sans'; }"
            "QLabel#title { color: #ffffff; font-size: 21px; font-weight: 600; }"
            "QPushButton { background: #252525; color: #e8e8e8; border: 1px solid #35485c; padding: 8px 18px; }"
            "QPushButton:hover { background: #59427e; }"
            "QPushButton#close { background: #59427e; }");

        auto *dialogLayout = new QVBoxLayout(this);
        dialogLayout->setContentsMargins(24, 20, 24, 20);
        auto *scroll = new QScrollArea;
        scroll->setFrameShape(QFrame::NoFrame);
        scroll->setWidgetResizable(true);
        auto *message = new QWidget;
        message->setObjectName("message");
        scroll->setWidget(message);
        dialogLayout->addWidget(scroll, 1);
        auto *layout = new QVBoxLayout(message);
        layout->setContentsMargins(0, 0, 10, 0);
        layout->setSpacing(12);

        auto *heading = new QHBoxLayout;
        auto *icon = new QLabel;
        icon->setPixmap(QPixmap(":/artwork/org.silenlinux.Welcome.png").scaled(48, 48, Qt::KeepAspectRatio, Qt::SmoothTransformation));
        heading->addWidget(icon);
        auto *headingText = new QVBoxLayout;
        auto *title = new QLabel("Welcome to Silen Linux");
        title->setObjectName("title");
        title->setWordWrap(true);
        headingText->addWidget(title);
        heading->addLayout(headingText);
        layout->addLayout(heading);

        auto *help = new QLabel("For help or to report a problem, join the Silen Linux Discord.");
        help->setWordWrap(true);
        layout->addWidget(help);
        layout->addStretch();

        auto *links = new QHBoxLayout;
        auto *website = new QPushButton("Website");
        auto *community = new QPushButton("Discord");
        auto *close = new QPushButton("Close");
        close->setObjectName("close");
        links->addWidget(website);
        links->addWidget(community);
        links->addStretch();
        links->addWidget(close);
        dialogLayout->addLayout(links);

        connect(website, &QPushButton::clicked, this, [] {
            QDesktopServices::openUrl(QUrl("https://silenlinux.org"));
        });
        connect(community, &QPushButton::clicked, this, [] {
            QDesktopServices::openUrl(QUrl("https://discord.gg/dN5TVZDxtW"));
        });
        connect(close, &QPushButton::clicked, this, &QDialog::accept);
    }
};

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    app.setApplicationName("Silen Welcome");
    app.setDesktopFileName("org.silenlinux.Welcome");

    if (QFile::exists("/run/initramfs/live"))
        return 0;

    const QString path = QDir(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation))
        .filePath("Silen Linux/Silen Welcome.conf");
    QSettings settings(path, QSettings::IniFormat);
    if (settings.value("dismissed", false).toBool())
        return 0;

    QDir().mkpath(QFileInfo(path).absolutePath());
    QTimer::singleShot(500, &app, [&settings] {
        settings.setValue("dismissed", true);
        settings.sync();
    });

    Welcome window;
    if (app.arguments().contains("--preview"))
        QTimer::singleShot(800, &app, &QApplication::quit);
    window.show();
    return app.exec();
}
