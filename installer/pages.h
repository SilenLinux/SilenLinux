#pragma once

#include "state.h"
#include "region.h"

#include <QWidget>

class QButtonGroup;
class QRadioButton;

class QFormLayout;
class QCheckBox;
class QComboBox;
class QLabel;
class QLineEdit;
class QPlainTextEdit;
class QProgressBar;
class QPushButton;
class QScrollArea;
class QTableWidget;
class QToolButton;
class QVBoxLayout;

class Page : public QWidget {
    Q_OBJECT
public:
    explicit Page(QWidget *parent = nullptr);

    virtual QString title() const = 0;
    virtual QString subtitle() const = 0;
    virtual bool validate() = 0;
    virtual QWidget *initialFocus() = 0;
    virtual bool canContinue() const { return true; }

    void setError(const QString &message);
    void clearError();
    void revealError();
    void revealWidget(QWidget *widget);
    QString error() const;

protected:
    QVBoxLayout *contentLayout() const { return m_contentLayout; }
    QLabel *addSection(const QString &text);

private:
    QVBoxLayout *m_contentLayout = nullptr;
    QLabel *m_error = nullptr;
    QScrollArea *m_scroll = nullptr;
};

class WelcomePage : public Page {
    Q_OBJECT
public:
    explicit WelcomePage(const QString &liveProfile, QWidget *parent = nullptr);
    QString title() const override;
    QString subtitle() const override;
    bool validate() override;
    QWidget *initialFocus() override;
    void applyTo(InstallerState &state) const;

private:
    QString m_profile;
};

class RegionPage : public Page {
    Q_OBJECT
public:
    explicit RegionPage(QWidget *parent = nullptr);
    QString title() const override;
    QString subtitle() const override;
    bool validate() override;
    QWidget *initialFocus() override;
    void applyTo(InstallerState &state) const;

private:
    QPushButton *addChoice(QFormLayout *form, const QString &label, const QString &placeholder,
                           const QList<RegionChoice> &choices, const QString &initial);

    QPushButton *m_language = nullptr;
    QPushButton *m_locale = nullptr;
    QPushButton *m_timezone = nullptr;
    QPushButton *m_keyboard = nullptr;
};

class StoragePage : public Page {
    Q_OBJECT
public:
    explicit StoragePage(QWidget *parent = nullptr);
    QString title() const override;
    QString subtitle() const override;
    bool validate() override;
    QWidget *initialFocus() override;

    void setScanning(bool scanning);
    void setDisks(const QList<DiskInfo> &disks, const QString &message);
    void setScanError(const QString &message);
    void selectDisk(const QString &path, const QString &sequence);
    const DiskInfo *selectedDisk() const;
    void clearSelection();

protected:
    void resizeEvent(QResizeEvent *event) override;

signals:
    void scanRequested();
    void selectionChanged();

private:
    void updateDetails();
    QTableWidget *m_table = nullptr;
    QPushButton *m_scan = nullptr;
    QLabel *m_status = nullptr;
    QLabel *m_details = nullptr;
    QList<DiskInfo> m_disks;
};

class AccountPage : public Page {
    Q_OBJECT
public:
    explicit AccountPage(QWidget *parent = nullptr);
    QString title() const override;
    QString subtitle() const override;
    bool validate() override;
    QWidget *initialFocus() override;

    void setValues(const InstallerState &state);
    void applyTo(InstallerState &state) const;
    void clearSecrets();

private:
    QLineEdit *m_username = nullptr;
    QLineEdit *m_hostname = nullptr;
    QLineEdit *m_password = nullptr;
    QLineEdit *m_confirm = nullptr;
    QCheckBox *m_showPassword = nullptr;
};

class DesktopPage : public Page {
    Q_OBJECT
public:
    explicit DesktopPage(const QString &profile, QWidget *parent = nullptr);
    QString title() const override;
    QString subtitle() const override;
    bool validate() override;
    QWidget *initialFocus() override;
    bool canContinue() const override;
    void applyTo(InstallerState &state) const;

signals:
    void selectionChanged();

private:
    QString m_profile;
    QString m_choice;
    bool m_end4Available = false;
    QRadioButton *m_end4 = nullptr;
    QRadioButton *m_fresh = nullptr;
};

class ReviewPage : public Page {
    Q_OBJECT
public:
    explicit ReviewPage(QWidget *parent = nullptr);
    QString title() const override;
    QString subtitle() const override;
    bool validate() override;
    QWidget *initialFocus() override;
    bool canContinue() const override;

    void setState(const InstallerState &state);
    QString confirmation() const;
    QString expectedConfirmation() const;

signals:
    void confirmationChanged();

private:
    void updateInstallState();

    QLabel *m_summary = nullptr;
    QLabel *m_confirmationText = nullptr;
    QLabel *m_diskWarning = nullptr;
    QLineEdit *m_confirmation = nullptr;
    QTableWidget *m_partitions = nullptr;
    QString m_diskPath;
    QString m_diskSequence;
    bool m_ready = false;
};

class ProgressPage : public Page {
    Q_OBJECT
public:
    explicit ProgressPage(QWidget *parent = nullptr);
    QString title() const override;
    QString subtitle() const override;
    bool validate() override { return true; }
    QWidget *initialFocus() override;
    bool canContinue() const override { return false; }

    void begin(int totalStages);
    void setStage(int stage, int total, const QString &label);
    void appendLog(const QString &line);
    void finishSuccess(const QString &message);
    void finishFailure(const QString &message);
    void reset();

signals:
    void backRequested();

private:
    QLabel *m_status = nullptr;
    QLabel *m_stage = nullptr;
    QProgressBar *m_progress = nullptr;
    QPlainTextEdit *m_log = nullptr;
    QToolButton *m_details = nullptr;
    QPushButton *m_back = nullptr;
    bool m_failed = false;
};

class CompletionPage : public Page {
    Q_OBJECT
public:
    explicit CompletionPage(QWidget *parent = nullptr);
    QString title() const override;
    QString subtitle() const override;
    bool validate() override { return true; }
    QWidget *initialFocus() override;
    bool canContinue() const override { return false; }

    void setDetails(const QString &user, const QString &hostname, const QString &disk);

signals:
    void rebootRequested();

private:
    QLabel *m_details = nullptr;
    QPushButton *m_reboot = nullptr;
};
