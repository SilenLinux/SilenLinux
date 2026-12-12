#include <QApplication>
#include <QComboBox>
#include <QFile>
#include <QFormLayout>
#include <QIcon>
#include <QInputDialog>
#include <QLabel>
#include <QLineEdit>
#include <QListWidget>
#include <QMessageBox>
#include <QPlainTextEdit>
#include <QPushButton>
#include <QProcess>
#include <QRegularExpression>
#include <QTimer>
#include <QVBoxLayout>
#include <QWizard>
#include <QWizardPage>

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    app.setApplicationName("Silen Installer");
    app.setDesktopFileName("silen-installer");
    QWizard window;
    window.setWindowTitle("Install Silen Linux");
    window.setWindowIcon(QIcon(":/artwork/silen.svg"));
    window.setWizardStyle(QWizard::ModernStyle);
    window.setButtonLayout({QWizard::BackButton, QWizard::NextButton, QWizard::CancelButton});
    window.setButtonText(QWizard::NextButton, "Continue");
    window.resize(980, 670);
    window.setStyleSheet(
        "QWidget { background: #141414; color: #e8e8e8; font: 14px 'Noto Sans'; }"
        "QLineEdit,QComboBox,QListWidget,QPlainTextEdit { background: #1c1c1c; border: 1px solid #2c2c2c; padding: 8px; selection-background-color: #395470; }"
        "QPushButton { background: #252525; border: 1px solid #35485c; padding: 8px 18px; }"
        "QPushButton:hover { background: #395470; } QPushButton:disabled { color: #999; }");
    auto page = [&](const QString &title, const QString &subtitle, QLayout *layout) {
        auto *p = new QWizardPage;
        p->setTitle(title);
        p->setSubTitle(subtitle);
        p->setLayout(layout);
        window.addPage(p);
        return p;
    };

    auto *welcome = new QVBoxLayout;
    auto *art = new QLabel;
    art->setPixmap(QPixmap(":/artwork/installer-pic.png").scaled(800, 280, Qt::KeepAspectRatio, Qt::SmoothTransformation));
    art->setAlignment(Qt::AlignCenter);
    welcome->addWidget(art);
    welcome->addWidget(new QLabel("Reliable by default. Powerful when you want it."));
    welcome->addStretch();
    page("Silen Linux 2.0 | Event Horizon", "Install the complete COSMIC desktop from this medium.", welcome);

    auto *region = new QFormLayout;
    auto *zone = new QComboBox;
    zone->addItems({"UTC", "America/Los_Angeles", "America/New_York", "Asia/Kolkata",
                    "Asia/Tokyo", "Australia/Sydney", "Europe/Berlin", "Europe/London"});
    region->addRow("Language", new QLabel("English (C.UTF-8)"));
    region->addRow("Keyboard", new QLabel("US"));
    region->addRow("Timezone", zone);
    page("Region", "Set the installed system’s timezone.", region);

    auto *storage = new QVBoxLayout;
    auto *diskList = new QListWidget;
    auto *scan = new QPushButton("Scan drives");
    auto *scanStatus = new QLabel;
    storage->addWidget(diskList);
    storage->addWidget(scanStatus);
    storage->addWidget(scan);
    int storageId = window.addPage(new QWizardPage);
    auto *storagePage = window.page(storageId);
    storagePage->setTitle("Storage");
    storagePage->setSubTitle("Automatic GPT installation erases the entire selected disk.");
    storagePage->setLayout(storage);
    const QString helper = "/usr/libexec/silen/install-system";
    QProcess discovery;
    QObject::connect(&discovery, &QProcess::errorOccurred, &window, [&](QProcess::ProcessError) {
        scanStatus->setText("Disk discovery is unavailable in this environment.");
    });
    QObject::connect(&discovery, &QProcess::finished, &window, [&](int code, QProcess::ExitStatus status) {
        if (code || status != QProcess::NormalExit) {
            scanStatus->setText(QString::fromUtf8(discovery.readAllStandardError()).trimmed());
            return;
        }
        for (auto line : discovery.readAllStandardOutput().split('\n')) {
            auto fields = line.split('\t');
            if (fields.size() != 3)
                continue;
            auto *item = new QListWidgetItem(QString::fromUtf8(fields[0] + "   " + fields[2]), diskList);
            item->setData(Qt::UserRole, QString::fromUtf8(fields[0]));
            item->setData(Qt::UserRole + 1, QString::fromUtf8(fields[1]));
        }
        scanStatus->setText(diskList->count() ? "Select a disk to continue." : "No eligible installation drives found.");
    });
    QObject::connect(scan, &QPushButton::clicked, &window, [&] {
        if (discovery.state() != QProcess::NotRunning)
            return;
        diskList->clear();
        scanStatus->setText("Scanning drives");
        discovery.start(helper, {"--list"});
    });

    auto *account = new QFormLayout;
    auto *user = new QLineEdit;
    auto *host = new QLineEdit("silen");
    auto *password = new QLineEdit;
    auto *again = new QLineEdit;
    password->setEchoMode(QLineEdit::Password);
    again->setEchoMode(QLineEdit::Password);
    account->addRow("Username", user);
    account->addRow("Hostname", host);
    account->addRow("Password", password);
    account->addRow("Confirm password", again);
    const int accountId = window.addPage(new QWizardPage);
    window.page(accountId)->setTitle("User account");
    window.page(accountId)->setSubTitle("Create an account for authenticated desktop and administrative access.");
    window.page(accountId)->setLayout(account);

    auto *summary = new QVBoxLayout;
    auto *details = new QLabel;
    details->setTextFormat(Qt::PlainText);
    auto *install = new QPushButton("Confirm erase and install");
    summary->addWidget(details);
    summary->addWidget(install);
    summary->addStretch();
    auto *summaryPage = page("Summary", "Check the installation settings before proceeding.", summary);
    summaryPage->setFinalPage(true);

    auto *progress = new QPlainTextEdit;
    progress->setReadOnly(true);
    QDialog operation(&window);
    operation.setWindowTitle("Installing Silen Linux");
    operation.resize(680, 420);
    operation.setModal(true);
    auto *operationLayout = new QVBoxLayout(&operation);
    operationLayout->addWidget(progress);
    QProcess backend;
    backend.setProcessChannelMode(QProcess::MergedChannels);
    QObject::connect(&operation, &QDialog::rejected, &window, [&] {
        if (backend.state() != QProcess::NotRunning)
            operation.show();
    });
    QObject::connect(&backend, &QProcess::readyReadStandardOutput, &window, [&] {
        progress->moveCursor(QTextCursor::End);
        progress->insertPlainText(QString::fromUtf8(backend.readAllStandardOutput()));
    });
    QObject::connect(&backend, &QProcess::finished, &window, [&](int code, QProcess::ExitStatus status) {
        if (code == 0 && status == QProcess::NormalExit) {
            operation.setWindowTitle("Installation complete");
            QMessageBox::information(&operation, "Installation complete", "Remove the installation medium and reboot.");
        } else {
            operation.setWindowTitle("Installation failed");
            progress->appendPlainText("Installation stopped. Review the error above.");
        }
    });
    QObject::connect(&backend, &QProcess::errorOccurred, &window, [&](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            progress->appendPlainText("Could not start the administrative helper.");
    });

    QObject::connect(&window, &QWizard::currentIdChanged, &window, [&](int id) {
        if (id == storageId)
            scan->click();
        if (window.page(id) != summaryPage)
            return;
        const auto *selected = diskList->currentItem();
        QFile profile("/usr/share/silen/live-profile");
        const auto graphics = profile.open(QIODevice::ReadOnly) ? QString::fromUtf8(profile.readAll()).trimmed() : "Unavailable";
        details->setText(QString("Disk: %1\nStorage: GPT, FAT32 EFI, ext4 root\nUser: %2\nHostname: %3\nLanguage: English (C.UTF-8)\nKeyboard: US\nTimezone: %4\nDesktop: COSMIC\nGraphics: %5")
            .arg(selected ? selected->text() : "No disk selected", user->text(), host->text(), zone->currentText(), graphics));
        install->setEnabled(selected);
    });
    QObject::connect(install, &QPushButton::clicked, &window, [&] {
        const auto *target = diskList->currentItem();
        if (!target || backend.state() != QProcess::NotRunning)
            return;
        const QRegularExpression username("^[a-z_][a-z0-9_-]{0,30}$");
        const QRegularExpression hostname("^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$");
        const auto secret = password->text().toUtf8();
        if (!username.match(user->text()).hasMatch() || user->text() == "root" ||
            !hostname.match(host->text()).hasMatch() || secret.size() < 8 || secret.size() > 256 ||
            secret.contains(':') || secret.contains('\n') || secret.contains('\r') || secret.contains('\0') ||
            password->text() != again->text()) {
            QMessageBox::warning(&window, "Check the account", "Enter a valid username and hostname and matching passwords of at least eight characters.");
            return;
        }
        const QString disk = target->data(Qt::UserRole).toString();
        const QString expected = "ERASE " + disk;
        const QString confirmation = QInputDialog::getText(&window, "Confirm disk erasure",
            "All existing data on " + disk + " will be erased. Type " + expected + " to continue.");
        if (confirmation != expected)
            return;
        QByteArray request;
        for (const auto &field : {disk, target->data(Qt::UserRole + 1).toString(), confirmation,
                                  user->text(), host->text(), QString("us"), zone->currentText(), password->text()}) {
            request += field.toUtf8();
            request += '\0';
        }
        password->clear();
        again->clear();
        progress->clear();
        operation.setWindowTitle("Installing Silen Linux");
        operation.show();
        backend.start("/usr/bin/sudo", {"-n", "--", "/usr/bin/unshare", "--mount", "--propagation",
                                        "private", "--", helper});
        backend.write(request);
        backend.closeWriteChannel();
        request.fill('\0');
    });
    if (app.arguments().contains("--preview"))
        QTimer::singleShot(200, &app, &QApplication::quit);
    window.show();
    return app.exec();
}
