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
        resize(QSize(720, 440).boundedTo(screen()->availableGeometry().size() - QSize(40, 40)));
        setStyleSheet(
            "QDialog, QScrollArea, QWidget#message { background: #141414; }"
            "QLabel { color: #e8e8e8; font: 15px 'Noto Sans'; }"
            "QLabel#title { color: #ffffff; font-size: 30px; font-weight: 600; }"
            "QLabel#tagline { color: #8ab4f8; font-size: 16px; }"
            "QLabel#signature { color: #a8b4c0; font-style: italic; }"
            "QPushButton { background: #252525; color: #e8e8e8; border: 1px solid #35485c; padding: 8px 18px; }"
            "QPushButton:hover { background: #395470; }"
            "QPushButton#close { background: #395470; }");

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
        icon->setPixmap(QPixmap(":/artwork/org.silenlinux.Welcome.png").scaled(80, 80, Qt::KeepAspectRatio, Qt::SmoothTransformation));
        heading->addWidget(icon);
        auto *headingText = new QVBoxLayout;
        auto *title = new QLabel("Welcome to Silen Linux");
        title->setObjectName("title");
        title->setWordWrap(true);
        auto *tagline = new QLabel("Reliable by default. Powerful when you want it.");
        tagline->setObjectName("tagline");
        tagline->setWordWrap(true);
        headingText->addWidget(title);
        headingText->addWidget(tagline);
        heading->addLayout(headingText);
        layout->addLayout(heading);

        auto *thanks = new QLabel("Thank you for installing Silen Linux!");
        thanks->setStyleSheet("font-size: 18px; color: #ffffff;");
        layout->addWidget(thanks);
        for (const auto &text : {
                 "It genuinely means a lot to me that you decided to give this project a try. I hope you have a great experience using Silen.",
                 "If you encounter any issues, have suggestions, or simply want to be part of the community, feel free to join our Discord server. You can find the link on our official website.",
                 "Thank you for being part of Silen's journey."}) {
            auto *label = new QLabel(text);
            label->setWordWrap(true);
            layout->addWidget(label);
        }
        auto *signature = new QLabel("Avren, developer of Silen Linux");
        signature->setObjectName("signature");
        layout->addWidget(signature);
        layout->addStretch();

        auto *links = new QHBoxLayout;
        auto *website = new QPushButton("Visit Website");
        auto *community = new QPushButton("Join the Community");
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
