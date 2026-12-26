#pragma once

#include "backend.h"
#include "state.h"

#include <QMainWindow>

class QLabel;
class QPushButton;
class QStackedWidget;
class QVBoxLayout;

class Page;
class WelcomePage;
class RegionPage;
class StoragePage;
class AccountPage;
class DesktopPage;
class ReviewPage;
class ProgressPage;
class CompletionPage;
class DiskScanner;
class InstallBackend;

class MainWindow : public QMainWindow {
    Q_OBJECT
public:
    explicit MainWindow(QWidget *parent = nullptr);
    ~MainWindow() override;

    void scanDisks();

protected:
    void resizeEvent(QResizeEvent *event) override;
    void closeEvent(QCloseEvent *event) override;

private:
    enum PageIndex { WelcomeIndex, RegionIndex, StorageIndex, AccountIndex, DesktopIndex,
                     ReviewIndex, ProgressIndex, CompletionIndex, PageCount };

    bool hyprlandEdition() const;
    int nextIndex(int index) const;
    int previousIndex(int index) const;

    void buildUi();
    void setPage(int index);
    void connectPages();
    void connectBackend();
    void updateNavigation();
    void updateHeader();
    void updateSidebar();
    void syncPagesToState();
    void continueClicked();
    void backClicked();
    void startInstallation();
    void clearSecrets();
    bool revalidateSelectedDisk(QString *error);
    void reboot();

    InstallerState m_state;
    QList<Page *> m_pages;
    WelcomePage *m_welcome = nullptr;
    RegionPage *m_region = nullptr;
    StoragePage *m_storage = nullptr;
    AccountPage *m_account = nullptr;
    DesktopPage *m_desktop = nullptr;
    ReviewPage *m_review = nullptr;
    ProgressPage *m_progress = nullptr;
    CompletionPage *m_completion = nullptr;

    QWidget *m_sidebar = nullptr;
    QList<QPushButton *> m_steps;
    QStackedWidget *m_stack = nullptr;
    QLabel *m_title = nullptr;
    QLabel *m_subtitle = nullptr;
    QPushButton *m_back = nullptr;
    QPushButton *m_continue = nullptr;
    QLabel *m_footerNote = nullptr;

    DiskScanner *m_scanner = nullptr;
    InstallBackend *m_backend = nullptr;
    int m_current = WelcomeIndex;
    int m_furthest = WelcomeIndex;
    bool m_scanning = false;
    bool m_scanned = false;
    bool m_installFailed = false;
};
