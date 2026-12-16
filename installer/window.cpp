#include "window.h"

#include "pages.h"
#include "theme.h"

#include <QApplication>
#include <QCloseEvent>
#include <QFile>
#include <QFileInfo>
#include <QFrame>
#include <QGuiApplication>
#include <QHBoxLayout>
#include <QIcon>
#include <QLabel>
#include <QMessageBox>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QPushButton>
#include <QScreen>
#include <QStackedWidget>
#include <QStandardPaths>
#include <QStyle>
#include <QTimer>
#include <QVBoxLayout>

namespace {
class LogoWidget : public QWidget {
public:
    explicit LogoWidget(QWidget *parent = nullptr) : QWidget(parent)
    {
        setFixedSize(34, 34);
    }

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter painter(this);
        painter.setRenderHint(QPainter::Antialiasing);
        const qreal scale = qMin(width(), height()) / 24.0;
        painter.scale(scale, scale);
        QPen pen(QColor(QStringLiteral("#adc7e2")));
        pen.setWidthF(1.65);
        pen.setCapStyle(Qt::RoundCap);
        pen.setJoinStyle(Qt::RoundJoin);
        painter.setPen(pen);
        QPainterPath path;
        path.moveTo(20, 6);
        path.lineTo(9, 6);
        path.lineTo(5, 10);
        path.lineTo(15, 14);
        path.lineTo(11, 18);
        path.lineTo(2, 18);
        painter.drawPath(path);
        painter.setBrush(QColor(QStringLiteral("#adc7e2")));
        painter.setPen(Qt::NoPen);
        painter.drawEllipse(QPointF(20, 6), 1.45, 1.45);
    }
};

QString stepName(int index)
{
    switch (index) {
    case 0: return QStringLiteral("Welcome");
    case 1: return QStringLiteral("Region");
    case 2: return QStringLiteral("Storage");
    case 3: return QStringLiteral("Account");
    case 4: return QStringLiteral("Review");
    case 5: return QStringLiteral("Install");
    case 6: return QStringLiteral("Finish");
    default: return {};
    }
}
} // namespace

MainWindow::MainWindow(QWidget *parent) : QMainWindow(parent)
{
    setWindowTitle(QStringLiteral("Install Silen Linux"));
    setWindowIcon(QIcon(QStringLiteral(":/artwork/installer-pic.png")));
    setMinimumSize(560, 400);
    if (auto *screen = QGuiApplication::primaryScreen()) {
        const auto available = screen->availableGeometry();
        resize(qMin(1000, qMax(minimumWidth(), available.width() - 80)),
               qMin(600, qMax(minimumHeight(), available.height() - 140)));
    } else {
        resize(1000, 600);
    }
    setStyleSheet(silenStyleSheet());

    QFile profileFile(QStringLiteral("/usr/share/silen/live-profile"));
    if (profileFile.open(QIODevice::ReadOnly))
        m_state.profile = QString::fromUtf8(profileFile.readAll()).trimmed();
    if (m_state.profile.isEmpty())
        m_state.profile = QStringLiteral("standard");

    m_scanner = new DiskScanner(this);
    m_backend = new InstallBackend(this);
    buildUi();
    connectPages();
    connectBackend();
    setPage(WelcomeIndex);
    QTimer::singleShot(0, this, [this] {
        activateWindow();
        raise();
    });
}

MainWindow::~MainWindow() = default;

void MainWindow::buildUi()
{
    auto *central = new QWidget;
    auto *layout = new QHBoxLayout(central);
    layout->setContentsMargins(0, 0, 0, 0);
    layout->setSpacing(0);
    setCentralWidget(central);

    m_sidebar = new QWidget;
    m_sidebar->setObjectName(QStringLiteral("Sidebar"));
    m_sidebar->setFixedWidth(212);
    auto *side = new QVBoxLayout(m_sidebar);
    side->setContentsMargins(16, 18, 12, 18);
    side->setSpacing(4);

    auto *brand = new QHBoxLayout;
    brand->setSpacing(10);
    brand->addWidget(new LogoWidget);
    auto *brandText = new QVBoxLayout;
    brandText->setSpacing(0);
    auto *brandTitle = new QLabel(QStringLiteral("Silen"));
    brandTitle->setObjectName(QStringLiteral("BrandTitle"));
    m_brandSub = new QLabel(QStringLiteral("Linux installer"));
    m_brandSub->setObjectName(QStringLiteral("BrandSub"));
    brandText->addWidget(brandTitle);
    brandText->addWidget(m_brandSub);
    brand->addLayout(brandText);
    brand->addStretch();
    side->addLayout(brand);
    side->addSpacing(24);

    for (int index = 0; index < PageCount; ++index) {
        auto *button = new QPushButton(QStringLiteral("%1   %2").arg(index + 1).arg(stepName(index)));
        button->setObjectName(QStringLiteral("step"));
        button->setCheckable(false);
        button->setAutoDefault(false);
        button->setFocusPolicy(Qt::StrongFocus);
        button->setProperty("active", false);
        button->setProperty("done", false);
        connect(button, &QPushButton::clicked, this, [this, index] {
            if (m_backend->state() != InstallBackend::State::Idle ||
                index > m_furthest || index >= ProgressIndex)
                return;
            syncPagesToState();
            setPage(index);
        });
        m_steps.append(button);
        side->addWidget(button);
    }
    side->addStretch();

    auto *offline = new QLabel(QStringLiteral("Offline installation"));
    offline->setObjectName(QStringLiteral("BrandSub"));
    auto *warning = new QLabel(QStringLiteral("The selected disk is erased."));
    warning->setObjectName(QStringLiteral("Hint"));
    warning->setWordWrap(true);
    side->addWidget(offline);
    side->addWidget(warning);
    layout->addWidget(m_sidebar);

    auto *content = new QWidget;
    content->setObjectName(QStringLiteral("Content"));
    auto *contentLayout = new QVBoxLayout(content);
    contentLayout->setContentsMargins(0, 0, 0, 0);
    contentLayout->setSpacing(0);

    auto *header = new QWidget;
    auto *headerLayout = new QVBoxLayout(header);
    headerLayout->setContentsMargins(28, 18, 28, 12);
    headerLayout->setSpacing(4);
    m_title = new QLabel;
    m_title->setObjectName(QStringLiteral("PageTitle"));
    m_title->setWordWrap(true);
    m_subtitle = new QLabel;
    m_subtitle->setObjectName(QStringLiteral("PageSub"));
    m_subtitle->setWordWrap(true);
    headerLayout->addWidget(m_title);
    headerLayout->addWidget(m_subtitle);
    contentLayout->addWidget(header);

    auto *rule = new QFrame;
    rule->setObjectName(QStringLiteral("Rule"));
    rule->setFrameShape(QFrame::HLine);
    contentLayout->addWidget(rule);

    m_stack = new QStackedWidget;
    m_welcome = new WelcomePage;
    m_region = new RegionPage;
    m_storage = new StoragePage;
    m_account = new AccountPage;
    m_review = new ReviewPage;
    m_progress = new ProgressPage;
    m_completion = new CompletionPage;
    m_pages = {m_welcome, m_region, m_storage, m_account, m_review, m_progress, m_completion};
    for (auto *page : m_pages)
        m_stack->addWidget(page);
    contentLayout->addWidget(m_stack, 1);

    auto *footer = new QWidget;
    footer->setObjectName(QStringLiteral("Footer"));
    auto *footerLayout = new QHBoxLayout(footer);
    footerLayout->setContentsMargins(20, 12, 20, 12);
    footerLayout->setSpacing(10);
    m_footerNote = new QLabel;
    m_footerNote->setObjectName(QStringLiteral("Hint"));
    m_footerNote->setWordWrap(true);
    footerLayout->addWidget(m_footerNote, 1);
    m_back = new QPushButton(QStringLiteral("Back"));
    m_back->setAutoDefault(false);
    m_back->setMinimumWidth(92);
    m_continue = new QPushButton(QStringLiteral("Continue"));
    m_continue->setObjectName(QStringLiteral("primary"));
    m_continue->setAutoDefault(false);
    m_continue->setDefault(true);
    m_continue->setMinimumWidth(130);
    footerLayout->addWidget(m_back);
    footerLayout->addWidget(m_continue);
    contentLayout->addWidget(footer);

    layout->addWidget(content, 1);

    m_welcome->setProfile(m_state.profile);
    connect(m_back, &QPushButton::clicked, this, &MainWindow::backClicked);
    connect(m_continue, &QPushButton::clicked, this, &MainWindow::continueClicked);
}

void MainWindow::connectPages()
{
    connect(m_storage, &StoragePage::scanRequested, this, &MainWindow::scanDisks);
    connect(m_storage, &StoragePage::selectionChanged, this, [this] {
        const auto *disk = m_storage->selectedDisk();
        if (disk && disk->eligible)
            m_state.selectDisk(*disk);
        else
            m_state.clearSelection();
        updateNavigation();
    });
    connect(m_review, &ReviewPage::confirmationChanged, this, &MainWindow::updateNavigation);
    connect(m_progress, &ProgressPage::backRequested, this, [this] {
        if (!m_installFailed)
            return;
        m_installFailed = false;
        setPage(ReviewIndex);
        m_review->setState(m_state);
        updateNavigation();
    });
    connect(m_completion, &CompletionPage::rebootRequested, this, &MainWindow::reboot);
}

void MainWindow::connectBackend()
{
    connect(m_scanner, &DiskScanner::finished, this, [this](const QList<DiskInfo> &disks, const QString &error) {
        m_scanning = false;
        m_scanned = true;
        m_storage->setScanning(false);
        if (!error.isEmpty()) {
            m_state.disks.clear();
            m_state.clearSelection();
            m_storage->setDisks({}, QString());
            m_storage->setScanError(error);
        } else {
            m_state.disks = disks;
            m_state.clearSelection();
            m_storage->setDisks(disks, QString());
        }
        updateNavigation();
    });

    connect(m_backend, &InstallBackend::logLine, m_progress, &ProgressPage::appendLog);
    connect(m_backend, &InstallBackend::stageChanged, m_progress, &ProgressPage::setStage);
    connect(m_backend, &InstallBackend::systemVerified, this, [this] {
        m_progress->appendLog(QStringLiteral("Installed system verification passed."));
    });
    connect(m_backend, &InstallBackend::stateChanged, this, [this] { updateNavigation(); });
    connect(m_backend, &InstallBackend::finished, this, [this](bool success, const QString &message) {
        if (success) {
            m_progress->finishSuccess(message);
            m_completion->setDetails(m_state.username, m_state.hostname, m_state.diskPath);
            m_furthest = qMax(m_furthest, int(CompletionIndex));
            setPage(CompletionIndex);
        } else {
            m_installFailed = true;
            m_progress->finishFailure(message);
            m_progress->appendLog(QStringLiteral("Error: ") + message);
        }
        updateNavigation();
    });
}

void MainWindow::setPage(int index)
{
    if (index < 0 || index >= m_pages.size())
        return;
    m_current = index;
    if (index < ProgressIndex)
        m_furthest = qMax(m_furthest, index);
    m_stack->setCurrentIndex(index);

    if (index == ReviewIndex) {
        syncPagesToState();
        m_review->setState(m_state);
    } else if (index == StorageIndex && !m_scanned && !m_scanning) {
        QTimer::singleShot(0, this, &MainWindow::scanDisks);
    }

    updateHeader();
    updateNavigation();
    updateSidebar();
    Page *page = m_pages.at(index);
    QTimer::singleShot(0, this, [this, page] {
        if (page != m_pages.at(m_current) || page->isAncestorOf(QApplication::focusWidget()))
            return;
        QWidget *focus = page->initialFocus();
        if (!focus || focus->focusPolicy() == Qt::NoFocus)
            focus = m_continue;
        focus->setFocus(Qt::OtherFocusReason);
        page->revealWidget(focus);
    });
}

void MainWindow::updateHeader()
{
    Page *page = m_pages.at(m_current);
    m_title->setText(page->title());
    m_subtitle->setText(page->subtitle());
    switch (m_current) {
    case WelcomeIndex: m_footerNote->setText(QStringLiteral("Step 1 of 7")); break;
    case RegionIndex: m_footerNote->setText(QStringLiteral("Step 2 of 7")); break;
    case StorageIndex: m_footerNote->setText(QStringLiteral("Step 3 of 7")); break;
    case AccountIndex: m_footerNote->setText(QStringLiteral("Step 4 of 7")); break;
    case ReviewIndex: m_footerNote->setText(QStringLiteral("Step 5 of 7. Install erases the selected disk.")); break;
    case ProgressIndex: m_footerNote->setText(QStringLiteral("Step 6 of 7. Do not power off the computer.")); break;
    default: m_footerNote->setText(QStringLiteral("Remove the installation medium before rebooting.")); break;
    }
}

void MainWindow::updateNavigation()
{
    const bool busy = m_backend->busy();
    const bool completion = m_current == CompletionIndex;
    bool canContinue = !busy && !completion && m_current != ProgressIndex;
    if (m_current == ReviewIndex)
        canContinue = canContinue && m_review->canContinue();

    m_back->setEnabled(!busy && m_current > WelcomeIndex &&
                       m_current != ProgressIndex && m_current != CompletionIndex);
    m_back->setVisible(true);

    if (m_current == ProgressIndex) {
        m_continue->setText(busy ? QStringLiteral("Installing...")
                                 : (m_installFailed ? QStringLiteral("Failed") : QStringLiteral("Installed")));
        m_continue->setEnabled(false);
    } else if (completion) {
        m_continue->setText(QStringLiteral("Close"));
        m_continue->setEnabled(true);
    } else {
        m_continue->setText(m_current == ReviewIndex ? QStringLiteral("Install") : QStringLiteral("Continue"));
        m_continue->setEnabled(canContinue);
    }
    updateSidebar();
}

void MainWindow::updateSidebar()
{
    const bool navigable = m_backend->state() == InstallBackend::State::Idle;
    for (int index = 0; index < m_steps.size(); ++index) {
        auto *button = m_steps.at(index);
        const bool active = index == m_current;
        const bool done = index < m_current || (index < ProgressIndex && index < m_furthest);
        if (button->property("active").toBool() != active) {
            button->setProperty("active", active);
            button->style()->unpolish(button);
            button->style()->polish(button);
        }
        if (button->property("done").toBool() != done) {
            button->setProperty("done", done);
            button->style()->unpolish(button);
            button->style()->polish(button);
        }
        const bool clickable = navigable && index < ProgressIndex && index <= m_furthest;
        button->setEnabled(clickable || active);
    }
}

void MainWindow::syncPagesToState()
{
    m_region->applyTo(m_state);
    m_account->applyTo(m_state);
    if (const auto *disk = m_storage->selectedDisk()) {
        if (disk->eligible)
            m_state.selectDisk(*disk);
        else
            m_state.clearSelection();
    }
}

void MainWindow::continueClicked()
{
    if (m_backend->busy())
        return;
    if (m_current == CompletionIndex) {
        close();
        return;
    }
    if (m_current == ProgressIndex)
        return;

    Page *page = m_pages.at(m_current);
    if (!page->validate()) {
        page->revealError();
        return;
    }
    syncPagesToState();

    if (m_current == ReviewIndex) {
        startInstallation();
        return;
    }
    setPage(m_current + 1);
}

void MainWindow::backClicked()
{
    if (m_backend->busy() || m_current <= WelcomeIndex ||
        m_current == ProgressIndex || m_current == CompletionIndex)
        return;
    syncPagesToState();
    setPage(m_current - 1);
}

void MainWindow::scanDisks()
{
    if (m_scanning)
        return;
    m_scanning = true;
    m_state.clearSelection();
    m_storage->clearSelection();
    m_storage->clearError();
    m_storage->setScanning(true);
    m_scanner->scan();
    updateNavigation();
}

bool MainWindow::revalidateSelectedDisk(QString *error)
{
    if (m_state.diskPath.isEmpty() || m_state.diskSequence.isEmpty()) {
        *error = QStringLiteral("No disk is selected.");
        return false;
    }
    const QFileInfo info(m_state.diskPath);
    if (!info.exists() || info.isSymLink()) {
        *error = QStringLiteral("The selected disk is no longer present.");
        return false;
    }
    const QString name = info.fileName();
    QFile seqFile(QStringLiteral("/sys/class/block/%1/diskseq").arg(name));
    if (!seqFile.open(QIODevice::ReadOnly)) {
        *error = QStringLiteral("The selected disk identity cannot be checked.");
        return false;
    }
    const QString sequence = QString::fromUtf8(seqFile.readAll()).trimmed();
    if (sequence != m_state.diskSequence) {
        *error = QStringLiteral("The selected disk changed since it was scanned. Scan again and reselect it.");
        return false;
    }
    QFile roFile(QStringLiteral("/sys/class/block/%1/ro").arg(name));
    if (roFile.open(QIODevice::ReadOnly) && roFile.readAll().trimmed() == "1") {
        *error = QStringLiteral("The selected disk is read-only.");
        return false;
    }
    return true;
}

void MainWindow::startInstallation()
{
    if (!m_region->validate()) {
        setPage(RegionIndex);
        m_region->revealError();
        return;
    }
    if (!m_storage->validate()) {
        setPage(StorageIndex);
        m_storage->revealError();
        return;
    }
    if (!m_account->validate()) {
        setPage(AccountIndex);
        m_account->revealError();
        return;
    }
    syncPagesToState();
    m_review->setState(m_state);
    if (!m_review->validate()) {
        m_review->revealError();
        return;
    }

    QString problem;
    if (!revalidateSelectedDisk(&problem)) {
        m_review->setError(problem);
        m_review->revealError();
        scanDisks();
        return;
    }

    InstallRequest request;
    request.disk = m_state.diskPath;
    request.sequence = m_state.diskSequence;
    request.confirmation = m_state.confirmation = m_review->confirmation();
    request.username = m_state.username;
    request.hostname = m_state.hostname;
    request.keyboard = m_state.keyboard;
    request.keyboardVariant = m_state.keyboardVariant;
    request.language = m_state.language;
    request.locale = m_state.locale;
    request.timezone = m_state.timezone;
    request.password = m_state.password;

    m_installFailed = false;
    m_progress->begin(11);
    setPage(ProgressIndex);
    m_backend->start(request);
    clearSecrets();
    updateNavigation();
}

void MainWindow::clearSecrets()
{
    m_state.clearSecrets();
    m_account->clearSecrets();
}

void MainWindow::reboot()
{
    const auto answer = QMessageBox::question(
        this, QStringLiteral("Reboot now"),
        QStringLiteral("Remove the installation medium from the computer, then reboot into Silen Linux."),
        QMessageBox::Yes | QMessageBox::No, QMessageBox::No);
    if (answer != QMessageBox::Yes)
        return;
    const QString sudo = QStandardPaths::findExecutable(QStringLiteral("sudo"));
    if (sudo.isEmpty()) {
        m_completion->setError(QStringLiteral("sudo is missing. Reboot manually."));
        return;
    }
    if (!QProcess::startDetached(sudo, {QStringLiteral("-n"), QStringLiteral("systemctl"), QStringLiteral("reboot")}))
        m_completion->setError(QStringLiteral("The reboot command could not be started. Reboot manually."));
}

void MainWindow::resizeEvent(QResizeEvent *event)
{
    QMainWindow::resizeEvent(event);
    const int width = event->size().width();
    if (m_sidebar)
        m_sidebar->setFixedWidth(width < 900 ? 168 : 212);
    if (m_brandSub)
        m_brandSub->setVisible(width >= 820);
    if (m_footerNote)
        m_footerNote->setVisible(width >= 760);
}

void MainWindow::closeEvent(QCloseEvent *event)
{
    if (m_backend->busy()) {
        QMessageBox::warning(this, QStringLiteral("Installation in progress"),
                             QStringLiteral("The installation is still running. Wait for it to finish before closing the installer."));
        event->ignore();
        return;
    }
    event->accept();
}
