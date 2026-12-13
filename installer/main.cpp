#include <QApplication>
#include <QCloseEvent>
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
#include <QProcess>
#include <QPushButton>
#include <QRegularExpression>
#include <QTextCursor>
#include <QTimer>
#include <QVBoxLayout>
#include <QWizard>
#include <QWizardPage>

#include <functional>

class InstallerWizard : public QWizard {
public:
    std::function<bool(int)> validate;
    std::function<bool()> canClose;
    bool validateCurrentPage() override {
        return !validate || validate(currentId());
    }
    void closeEvent(QCloseEvent *event) override {
        if (canClose && !canClose()) {
            event->ignore();
            return;
        }
        QWizard::closeEvent(event);
    }
};

class ProgressPage : public QWizardPage {
public:
    bool complete = false;
    bool isComplete() const override { return complete; }
};

int main(int argc, char **argv) {
    QApplication app(argc, argv);
    app.setApplicationName("Silen Installer");
    app.setDesktopFileName("silen-installer");
    InstallerWizard window;
    window.setWindowTitle("Install Silen Linux");
    window.setWindowIcon(QIcon(":/artwork/silen.svg"));
    window.setWizardStyle(QWizard::ModernStyle);
    window.setButtonLayout({QWizard::BackButton, QWizard::NextButton, QWizard::CancelButton});
    window.setButtonText(QWizard::NextButton, "Continue");
    window.setOption(QWizard::NoBackButtonOnStartPage);
    window.resize(980, 670);
    window.setStyleSheet(
        "QWidget { background: #141414; color: #e8e8e8; font: 14px 'Noto Sans'; }"
        "QLineEdit,QComboBox,QListWidget,QPlainTextEdit { background: #1c1c1c; border: 1px solid #2c2c2c; padding: 8px; selection-background-color: #395470; }"
        "QPushButton { background: #252525; border: 1px solid #35485c; padding: 8px 18px; }"
        "QPushButton:hover { background: #395470; } QPushButton:disabled { color: #999; }"
        "QLabel#note { color: #a8b4c0; }"
        "QLabel#warning { color: #e3b341; }");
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
    auto *tagline = new QLabel("Reliable by default. Powerful when you want it.");
    tagline->setStyleSheet("font-size: 18px; color: #8ab4f8;");
    welcome->addWidget(tagline);
    welcome->addWidget(new QLabel("This installer sets up the complete Silen Linux system on this computer."));
    welcome->addWidget(new QLabel("It writes a new GPT partition table, creates an EFI system partition and an ext4 root, and installs the signed base system from this medium."));
    welcome->addWidget(new QLabel("The installation is offline. No network access is required."));
    welcome->addStretch();
    page("Silen Linux", "Welcome to the installer.", welcome);

    auto *region = new QFormLayout;
    auto *zone = new QComboBox;
    zone->addItems({"UTC", "America/Los_Angeles", "America/New_York", "Asia/Kolkata",
                    "Asia/Tokyo", "Australia/Sydney", "Europe/Berlin", "Europe/London"});
    region->addRow("Language", new QLabel("English (C.UTF-8)"));
    region->addRow("Keyboard", new QLabel("US"));
    region->addRow("Timezone", zone);
    auto *regionNote = new QLabel("The console keeps the US layout after installation. The desktop can add other layouts.");
    regionNote->setObjectName("note");
    regionNote->setWordWrap(true);
    region->addRow(regionNote);
    page("Region", "Choose the system language, keyboard and timezone.", region);

    auto *storage = new QVBoxLayout;
    auto *diskList = new QListWidget;
    auto *scan = new QPushButton("Scan drives");
    auto *scanStatus = new QLabel;
    scanStatus->setObjectName("note");
    scanStatus->setWordWrap(true);
    auto *storageWarning = new QLabel("The selected disk will be erased completely. This cannot be undone.");
    storageWarning->setObjectName("warning");
    storage->addWidget(diskList);
    storage->addWidget(scanStatus);
    storage->addWidget(scan);
    storage->addWidget(storageWarning);
    auto *storagePage = page("Storage", "Automatic GPT installation erases the entire selected disk.", storage);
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
        diskList->clear();
        for (auto line : QString::fromUtf8(discovery.readAllStandardOutput()).split('\n')) {
            auto fields = line.split('\t');
            if (fields.size() != 3)
                continue;
            auto *item = new QListWidgetItem(fields[0] + "   " + fields[2], diskList);
            item->setData(Qt::UserRole, fields[0]);
            item->setData(Qt::UserRole + 1, fields[1]);
        }
        scanStatus->setText(diskList->count() ? "Select the disk to use." : "No eligible installation drives found.");
        window.button(QWizard::NextButton)->setEnabled(window.currentId() != window.pageIds().at(2) || diskList->count());
    });
    QObject::connect(scan, &QPushButton::clicked, &window, [&] {
        if (discovery.state() != QProcess::NotRunning)
            return;
        scan->setEnabled(false);
        diskList->clear();
        scanStatus->setText("Scanning drives");
        discovery.start(helper, {"--list"});
    });
    QObject::connect(&discovery, &QProcess::finished, scan, [&] { scan->setEnabled(true); });
    QObject::connect(diskList, &QListWidget::currentRowChanged, &window, [&] {
        if (window.currentId() == window.pageIds().at(2))
            window.button(QWizard::NextButton)->setEnabled(diskList->currentItem() != nullptr);
    });

    auto *desktop = new QVBoxLayout;
    auto *desktopTitle = new QLabel("COSMIC desktop");
    desktopTitle->setStyleSheet("font-size: 18px; color: #8ab4f8;");
    desktop->addWidget(desktopTitle);
    for (const auto &feature : {
             "COSMIC panel, launcher, Files, Edit, Terminal and Settings",
             "Firefox as the default browser",
             "NetworkManager, PipeWire and WirePlumber",
             "The signed Silen package repository and SPK",
             "Firmware and drivers for this image profile"}) {
        desktop->addWidget(new QLabel(QString("• ") + feature));
    }
    desktop->addStretch();
    auto *desktopNote = new QLabel("The installed system uses graphical login. The live user and live tools are removed.");
    desktopNote->setObjectName("note");
    desktopNote->setWordWrap(true);
    desktop->addWidget(desktopNote);
    page("Desktop", "The full Silen desktop is installed from this medium.", desktop);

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
    auto *accountNote = new QLabel("The account can use sudo through the silen-admin group. The password needs at least eight characters.");
    accountNote->setObjectName("note");
    accountNote->setWordWrap(true);
    account->addRow(accountNote);
    page("User account", "Create the account for desktop login and administration.", account);

    auto *summary = new QVBoxLayout;
    auto *details = new QLabel;
    details->setTextFormat(Qt::PlainText);
    details->setWordWrap(true);
    auto *summaryWarning = new QLabel("Continue to start the installation. The disk is erased at that point.");
    summaryWarning->setObjectName("warning");
    summary->addWidget(details);
    summary->addWidget(summaryWarning);
    summary->addStretch();
    auto *summaryPage = page("Summary", "Check the installation settings before proceeding.", summary);

    auto *progressLayout = new QVBoxLayout;
    auto *status = new QLabel("Preparing the installation.");
    auto *progress = new QPlainTextEdit;
    progress->setReadOnly(true);
    progress->setLineWrapMode(QPlainTextEdit::NoWrap);
    auto *reboot = new QPushButton("Reboot now");
    reboot->hide();
    progressLayout->addWidget(status);
    progressLayout->addWidget(progress);
    progressLayout->addWidget(reboot);
    auto *progressPage = new ProgressPage;
    progressPage->setTitle("Install");
    progressPage->setSubTitle("The installer is writing the Silen system to disk.");
    progressPage->setLayout(progressLayout);
    progressPage->setFinalPage(true);
    window.addPage(progressPage);
    const int progressId = window.pageIds().last();
    const int storageId = window.pageIds().at(2);
    const int accountId = window.pageIds().at(4);
    const int summaryId = window.pageIds().at(5);

    QProcess backend;
    backend.setProcessChannelMode(QProcess::MergedChannels);
    window.canClose = [&] { return backend.state() == QProcess::NotRunning; };
    QObject::connect(&backend, &QProcess::readyReadStandardOutput, &window, [&] {
        progress->moveCursor(QTextCursor::End);
        progress->insertPlainText(QString::fromUtf8(backend.readAllStandardOutput()));
        progress->moveCursor(QTextCursor::End);
    });
    QObject::connect(&backend, &QProcess::finished, &window, [&](int code, QProcess::ExitStatus processStatus) {
        if (code == 0 && processStatus == QProcess::NormalExit) {
            progressPage->complete = true;
            status->setText("Installation complete. Remove the installation medium and reboot.");
            reboot->show();
            window.button(QWizard::CancelButton)->setEnabled(false);
            window.button(QWizard::NextButton)->setEnabled(true);
            window.button(QWizard::NextButton)->setText("Finish");
            window.button(QWizard::BackButton)->setEnabled(false);
            QMessageBox::information(&window, "Installation complete", "Silen Linux is installed. Remove the installation medium and reboot.");
        } else {
            status->setText("Installation failed. Review the output above.");
            window.button(QWizard::CancelButton)->setEnabled(true);
            window.button(QWizard::BackButton)->setEnabled(false);
            window.button(QWizard::NextButton)->setEnabled(false);
        }
    });
    QObject::connect(&backend, &QProcess::errorOccurred, &window, [&](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            status->setText("The administrative helper could not be started.");
            window.button(QWizard::CancelButton)->setEnabled(true);
        }
    });
    QObject::connect(reboot, &QPushButton::clicked, &window, [&] {
        QProcess::startDetached("/usr/bin/sudo", {"-n", "systemctl", "reboot"});
    });

    QObject::connect(&window, &QWizard::currentIdChanged, &window, [&](int id) {
        if (id == storageId) {
            window.button(QWizard::NextButton)->setEnabled(diskList->currentItem() != nullptr);
            if (diskList->count() == 0 && discovery.state() == QProcess::NotRunning)
                scan->click();
        } else if (id == summaryId) {
            const auto *selected = diskList->currentItem();
            QFile profile("/usr/share/silen/live-profile");
            const auto graphics = profile.open(QIODevice::ReadOnly) ? QString::fromUtf8(profile.readAll()).trimmed() : "Unavailable";
            details->setText(QString("Disk: %1\nStorage: GPT, FAT32 EFI, ext4 root\nUser: %2\nHostname: %3\nLanguage: English (C.UTF-8)\nKeyboard: US\nTimezone: %4\nDesktop: COSMIC\nGraphics: %5")
                .arg(selected ? selected->text() : "No disk selected", user->text(), host->text(), zone->currentText(), graphics));
            window.button(QWizard::NextButton)->setEnabled(selected != nullptr);
        } else if (id == progressId) {
            window.button(QWizard::BackButton)->setEnabled(false);
            window.button(QWizard::CancelButton)->setEnabled(false);
            status->setText("Preparing the installation.");
            progress->clear();
            const auto *target = diskList->currentItem();
            if (!target) {
                status->setText("No installation disk is selected.");
                return;
            }
            const QString disk = target->data(Qt::UserRole).toString();
            const QString sequence = target->data(Qt::UserRole + 1).toString();
            const QString expected = "ERASE " + disk;
            QTimer::singleShot(100, &window, [&, disk, sequence, expected] {
                const QString confirmation = QInputDialog::getText(&window, "Confirm disk erasure",
                    "All existing data on " + disk + " will be erased. Type " + expected + " to continue.");
                if (confirmation != expected) {
                    window.back();
                    return;
                }
                QByteArray request;
                for (const auto &field : {disk, sequence, confirmation,
                                          user->text(), host->text(), QString("us"), zone->currentText(), password->text()}) {
                    request += field.toUtf8();
                    request += '\0';
                }
                password->clear();
                again->clear();
                backend.start("/usr/bin/sudo", {"-n", "--", "/usr/bin/unshare", "--mount", "--propagation",
                                                "private", "--", helper});
                backend.write(request);
                backend.closeWriteChannel();
                request.fill('\0');
            });
        }
    });

    window.validate = [&](int id) {
        if (id == storageId && !diskList->currentItem()) {
            QMessageBox::warning(&window, "Select a disk", "Choose the disk that will hold Silen Linux.");
            return false;
        }
        if (id == accountId) {
            const QRegularExpression username("^[a-z_][a-z0-9_-]{0,30}$");
            const QRegularExpression hostname("^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$");
            const auto secret = password->text().toUtf8();
            if (!username.match(user->text()).hasMatch() || user->text() == "root" ||
                !hostname.match(host->text()).hasMatch() || secret.size() < 8 || secret.size() > 256 ||
                secret.contains(':') || secret.contains('\n') || secret.contains('\r') || secret.contains('\0') ||
                password->text() != again->text()) {
                QMessageBox::warning(&window, "Check the account", "Enter a valid username and hostname and matching passwords of at least eight characters.");
                return false;
            }
        }
        return true;
    };

    if (app.arguments().contains("--preview"))
        QTimer::singleShot(200, &app, &QApplication::quit);
    window.show();
    return app.exec();
}
