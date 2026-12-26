#include "pages.h"

#include <QButtonGroup>
#include <QCheckBox>
#include <QColor>
#include <QRadioButton>
#include <QComboBox>
#include <QApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QFormLayout>
#include <QFrame>
#include <QHBoxLayout>
#include <QHeaderView>
#include <QLabel>
#include <QLineEdit>
#include <QPlainTextEdit>
#include <QProgressBar>
#include <QPushButton>
#include <QResizeEvent>
#include <QScrollArea>
#include <QScrollBar>
#include <QSignalBlocker>
#include <QSizePolicy>
#include <QStyle>
#include <QTableWidget>
#include <QToolButton>
#include <QVBoxLayout>

#include <algorithm>

namespace {
void repolish(QWidget *widget)
{
    widget->style()->unpolish(widget);
    widget->style()->polish(widget);
}

QString profileName(const QString &profile)
{
    if (profile == QStringLiteral("nvidia"))
        return QStringLiteral("COSMIC (NVIDIA 610)");
    if (profile == QStringLiteral("nvidia-legacy"))
        return QStringLiteral("COSMIC (NVIDIA 580 Legacy)");
    if (profile == QStringLiteral("umbriel"))
        return QStringLiteral("Umbriel");
    if (profile == QStringLiteral("hyprland"))
        return QStringLiteral("Hyprland");
    if (profile == QStringLiteral("niri"))
        return QStringLiteral("Niri");
    return QStringLiteral("COSMIC");
}

QString graphicsNote(const QString &graphics)
{
    if (graphics == QStringLiteral("nvidia"))
        return QStringLiteral("NVIDIA 610");
    if (graphics == QStringLiteral("nvidia-legacy"))
        return QStringLiteral("NVIDIA 580 Legacy");
    if (graphics == QStringLiteral("standard"))
        return QStringLiteral("Mesa graphics");
    return {};
}
} // namespace

Page::Page(QWidget *parent) : QWidget(parent)
{
    auto *outer = new QVBoxLayout(this);
    outer->setContentsMargins(0, 0, 0, 0);
    outer->setSpacing(0);

    auto *scroll = new QScrollArea(this);
    scroll->setFrameShape(QFrame::NoFrame);
    scroll->setWidgetResizable(true);
    scroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAsNeeded);
    m_scroll = scroll;
    auto *content = new QWidget;
    content->setObjectName(QStringLiteral("PageContent"));
    m_contentLayout = new QVBoxLayout(content);
    m_contentLayout->setContentsMargins(24, 8, 24, 16);
    m_contentLayout->setSpacing(10);
    scroll->setWidget(content);
    outer->addWidget(scroll);

    m_error = new QLabel;
    m_error->setObjectName(QStringLiteral("Error"));
    m_error->setWordWrap(true);
    m_error->hide();
    m_contentLayout->addWidget(m_error);
    connect(qApp, &QApplication::focusChanged, this, [this](QWidget *, QWidget *widget) {
        if (QApplication::mouseButtons() == Qt::NoButton)
            revealWidget(widget);
    });
}

void Page::setError(const QString &message)
{
    m_error->setText(message);
    m_error->setVisible(!message.isEmpty());
}

void Page::clearError()
{
    m_error->clear();
    m_error->hide();
}

void Page::revealError()
{
    if (m_error->isVisible() && m_scroll)
        m_scroll->verticalScrollBar()->setValue(0);
}

void Page::revealWidget(QWidget *widget)
{
    if (m_scroll && widget && isAncestorOf(widget))
        m_scroll->ensureWidgetVisible(widget, 0, 24);
}

QString Page::error() const
{
    return m_error->isVisible() ? m_error->text() : QString();
}

QLabel *Page::addSection(const QString &text)
{
    auto *label = new QLabel(text);
    label->setObjectName(QStringLiteral("SectionTitle"));
    label->setWordWrap(true);
    m_contentLayout->addWidget(label);
    return label;
}

WelcomePage::WelcomePage(const QString &liveProfile, QWidget *parent)
    : Page(parent), m_profile(liveProfile)
{
    QString graphics;
    QFile graphicsFile(QStringLiteral("/usr/share/silen/graphics-profile"));
    if (graphicsFile.open(QIODevice::ReadOnly))
        graphics = QString::fromUtf8(graphicsFile.readAll()).trimmed();
    const QString driverNote = graphicsNote(graphics);
    const QPixmap wallpaper(QStringLiteral("/usr/share/backgrounds/silen/silenlinux.png"));
    if (!wallpaper.isNull()) {
        auto *preview = new QLabel;
        preview->setPixmap(wallpaper.scaledToWidth(384, Qt::SmoothTransformation));
        contentLayout()->addWidget(preview);
    }
    addSection(profileName(liveProfile));
    if (!driverNote.isEmpty()) {
        auto *note = new QLabel(driverNote);
        note->setObjectName(QStringLiteral("PageSub"));
        contentLayout()->addWidget(note);
    }
    auto *storage = new QLabel(QStringLiteral("Installation erases the entire drive you select. "
                                               "Back up any files you want to keep."));
    storage->setObjectName(QStringLiteral("DiskWarning"));
    storage->setWordWrap(true);
    contentLayout()->addWidget(storage);
    contentLayout()->addStretch();
}

QString WelcomePage::title() const
{
    return QStringLiteral("Welcome to Silen Linux");
}

QString WelcomePage::subtitle() const
{
    return QStringLiteral("You can install offline.");
}

bool WelcomePage::validate()
{
    return true;
}

QWidget *WelcomePage::initialFocus()
{
    return nullptr;
}

void WelcomePage::applyTo(InstallerState &state) const
{
    state.profile = m_profile;
}

RegionPage::RegionPage(QWidget *parent) : Page(parent)
{
    auto *form = new QFormLayout;
    form->setRowWrapPolicy(QFormLayout::WrapLongRows);
    form->setFieldGrowthPolicy(QFormLayout::AllNonFixedFieldsGrow);
    form->setHorizontalSpacing(20);
    form->setVerticalSpacing(12);
    contentLayout()->addLayout(form);

    const auto locales = localeChoices();
    m_language = addChoice(form, "System language", "Search languages", locales, systemLocale(locales, "LC_MESSAGES"));
    m_locale = addChoice(form, "Regional formats", "Search countries or locale codes", locales, systemLocale(locales, "LC_TIME"));

    const auto zones = timezoneChoices();
    m_timezone = addChoice(form, "Timezone", "Search cities, countries or timezone IDs",
                           zones, suggestTimezone(zones));
    const auto keyboards = keyboardChoices();
    m_keyboard = addChoice(form, "Keyboard", "Search layouts or variants", keyboards, systemKeyboard(keyboards));

    auto *test = new QLineEdit;
    test->setPlaceholderText(QStringLiteral("Type here to test the layout"));
    form->addRow(QStringLiteral("Keyboard test"), test);

    auto *note = new QLabel(QStringLiteral("The installer uses English. System language applies to apps with translations."));
    note->setObjectName(QStringLiteral("Muted"));
    note->setWordWrap(true);
    contentLayout()->addWidget(note);
    contentLayout()->addStretch();
}

QString RegionPage::title() const
{
    return QStringLiteral("Region");
}

QString RegionPage::subtitle() const
{
    return QStringLiteral("");
}

bool RegionPage::validate()
{
    for (auto *button : {m_language, m_locale, m_timezone, m_keyboard}) {
        if (button->property("choice").toString().isEmpty()) {
            setError(QStringLiteral("The installation medium is missing data for %1.").arg(button->accessibleName()));
            return false;
        }
    }
    clearError();
    return true;
}

QWidget *RegionPage::initialFocus()
{
    return m_language;
}

void RegionPage::applyTo(InstallerState &state) const
{
    state.language = m_language->property("choice").toString();
    state.locale = m_locale->property("choice").toString();
    state.timezone = m_timezone->property("choice").toString();
    const auto keyboard = m_keyboard->property("choice").toString().split('+');
    state.keyboard = keyboard.value(0);
    state.keyboardVariant = keyboard.value(1);
    state.keyboardName = m_keyboard->toolTip();
}

QPushButton *RegionPage::addChoice(QFormLayout *form, const QString &label, const QString &placeholder,
                                  const QList<RegionChoice> &choices, const QString &initial)
{
    auto *button = new RegionButton;
    button->setText(QStringLiteral("Unavailable"));
    button->setAccessibleName(label);
    button->setSizePolicy(QSizePolicy::Ignored, QSizePolicy::Fixed);
    button->setMinimumWidth(140);
    button->setEnabled(!choices.isEmpty());
    form->addRow(label, button);
    for (const auto &choice : choices) {
        if (choice.id == initial) {
            button->setChoice(choice);
            break;
        }
    }
    connect(button, &QPushButton::clicked, this, [=, this] {
        const auto choice = chooseRegion(this, label, placeholder, choices, button->property("choice").toString());
        if (choice.id.isEmpty())
            return;
        if (button == m_keyboard && choice.id != button->property("choice").toString() &&
            !applyLiveKeyboard(choice.id)) {
            setError(QStringLiteral("The live keyboard layout could not be changed."));
            revealError();
            return;
        }
        button->setChoice(choice);
        clearError();
    });
    return button;
}

StoragePage::StoragePage(QWidget *parent) : Page(parent)
{
    auto *intro = new QLabel(
        QStringLiteral("Select the disk that will hold Silen Linux. Disks in use, the live medium, "
                       "read-only devices and disks smaller than 32 GiB cannot be used."));
    intro->setWordWrap(true);
    intro->setObjectName(QStringLiteral("Muted"));
    contentLayout()->addWidget(intro);

    m_table = new QTableWidget(0, 5);
    m_table->setHorizontalHeaderLabels({QStringLiteral("Device"), QStringLiteral("Model"),
                                        QStringLiteral("Capacity"), QStringLiteral("Partitions"),
                                        QStringLiteral("Status")});
    m_table->verticalHeader()->hide();
    m_table->setSelectionBehavior(QAbstractItemView::SelectRows);
    m_table->setSelectionMode(QAbstractItemView::SingleSelection);
    m_table->setEditTriggers(QAbstractItemView::NoEditTriggers);
    m_table->setTabKeyNavigation(false);
    m_table->setAlternatingRowColors(true);
    m_table->setMinimumHeight(170);
    m_table->setWordWrap(false);
    m_table->horizontalHeader()->setSectionResizeMode(0, QHeaderView::ResizeToContents);
    m_table->horizontalHeader()->setSectionResizeMode(1, QHeaderView::Stretch);
    m_table->horizontalHeader()->setSectionResizeMode(2, QHeaderView::ResizeToContents);
    m_table->horizontalHeader()->setSectionResizeMode(3, QHeaderView::Stretch);
    m_table->horizontalHeader()->setSectionResizeMode(4, QHeaderView::Stretch);
    m_table->horizontalHeader()->setMinimumSectionSize(64);
    contentLayout()->addWidget(m_table, 1);

    m_details = new QLabel(QStringLiteral("No disk selected."));
    m_details->setObjectName(QStringLiteral("Muted"));
    m_details->setWordWrap(true);
    contentLayout()->addWidget(m_details);

    auto *controls = new QHBoxLayout;
    m_scan = new QPushButton(QStringLiteral("Scan for disks"));
    controls->addWidget(m_scan);
    m_status = new QLabel(QStringLiteral("Not scanned yet."));
    m_status->setObjectName(QStringLiteral("Hint"));
    m_status->setWordWrap(true);
    controls->addWidget(m_status, 1);
    contentLayout()->addLayout(controls);

    auto *warning = new QLabel(
        QStringLiteral("The selected disk is erased completely, including every existing partition."));
    warning->setObjectName(QStringLiteral("DiskWarning"));
    warning->setWordWrap(true);
    contentLayout()->addWidget(warning);
    contentLayout()->addStretch();

    connect(m_scan, &QPushButton::clicked, this, &StoragePage::scanRequested);
    connect(m_table, &QTableWidget::itemSelectionChanged, this, [this] {
        const auto *disk = selectedDisk();
        if (!disk) {
            updateDetails();
            emit selectionChanged();
            return;
        }
        if (!disk->eligible) {
            setError(QStringLiteral("%1 cannot be used: %2").arg(disk->path, disk->status));
            updateDetails();
            emit selectionChanged();
            return;
        }
        clearError();
        updateDetails();
        emit selectionChanged();
    });
}

QString StoragePage::title() const
{
    return QStringLiteral("Choose your drive");
}

QString StoragePage::subtitle() const
{
    return QStringLiteral("");
}

bool StoragePage::validate()
{
    const auto *disk = selectedDisk();
    if (!disk) {
        setError(QStringLiteral("Select a disk before continuing."));
        return false;
    }
    if (!disk->eligible) {
        setError(QStringLiteral("%1 cannot be used: %2").arg(disk->path, disk->status));
        return false;
    }
    clearError();
    return true;
}

QWidget *StoragePage::initialFocus()
{
    return m_table;
}

void StoragePage::setScanning(bool scanning)
{
    m_scan->setEnabled(!scanning);
    if (scanning) {
        m_status->setText(QStringLiteral("Scanning disks..."));
        m_status->setObjectName(QStringLiteral("Hint"));
        repolish(m_status);
    }
}

void StoragePage::setDisks(const QList<DiskInfo> &disks, const QString &message)
{
    m_disks = disks;
    clearError();
    const QSignalBlocker blocker(m_table);
    m_table->clearSelection();
    m_table->setRowCount(disks.size());
    int eligible = 0;
    for (int row = 0; row < disks.size(); ++row) {
        const auto &disk = disks.at(row);
        if (disk.eligible)
            ++eligible;
        QStringList partitions;
        for (const auto &partition : disk.partitions) {
            QString text = partition.path;
            if (!partition.size.isEmpty())
                text += QStringLiteral(" (") + partition.size + QLatin1Char(')');
            if (!partition.type.isEmpty())
                text += QStringLiteral(" ") + partition.type;
            if (!partition.mountpoint.isEmpty())
                text += QStringLiteral(" at ") + partition.mountpoint;
            partitions.append(text);
        }
        const auto cells = QStringList{disk.path, disk.displayName(), disk.capacity(),
                                       partitions.isEmpty() ? QStringLiteral("None")
                                                            : partitions.join(QStringLiteral("; ")),
                                       disk.eligible ? QStringLiteral("Ready")
                                                     : QStringLiteral("Unavailable: ") + disk.status};
        for (int column = 0; column < cells.size(); ++column) {
            auto *item = new QTableWidgetItem(cells.at(column));
            if (!disk.eligible)
                item->setForeground(QColor(QStringLiteral("#66717a")));
            if (column == 0)
                item->setData(Qt::UserRole, row);
            m_table->setItem(row, column, item);
        }
    }
    m_table->clearSelection();
    m_table->setCurrentCell(-1, -1);
    if (!message.isEmpty()) {
        m_status->setText(message);
        m_status->setObjectName(QStringLiteral("Warning"));
    } else {
        m_status->setText(eligible > 0
                              ? QStringLiteral("%1 usable of %2 disks. Select one to continue.")
                                    .arg(eligible)
                                    .arg(disks.size())
                              : QStringLiteral("No usable disk was found. The installer needs a writable, "
                                               "non-removable disk of at least 32 GiB that is not in use."));
        m_status->setObjectName(QStringLiteral("Hint"));
    }
    repolish(m_status);
    updateDetails();
}

void StoragePage::setScanError(const QString &message)
{
    m_status->setText(message);
    m_status->setObjectName(QStringLiteral("Warning"));
    repolish(m_status);
    setError(message);
}

void StoragePage::selectDisk(const QString &path, const QString &sequence)
{
    for (int row = 0; row < m_disks.size(); ++row) {
        const auto &disk = m_disks.at(row);
        if (disk.path != path || disk.sequence != sequence || !disk.eligible)
            continue;
        m_table->selectRow(row);
        m_table->setCurrentCell(row, 0);
        updateDetails();
        return;
    }
}

const DiskInfo *StoragePage::selectedDisk() const
{
    const auto rows = m_table->selectionModel()->selectedRows();
    if (rows.isEmpty())
        return nullptr;
    const int row = rows.first().row();
    if (row < 0 || row >= m_disks.size())
        return nullptr;
    return &m_disks.at(row);
}

void StoragePage::clearSelection()
{
    m_table->clearSelection();
    m_table->setCurrentCell(-1, -1);
    updateDetails();
}

void StoragePage::resizeEvent(QResizeEvent *event)
{
    Page::resizeEvent(event);
    const bool narrow = event->size().width() < 520;
    m_table->setColumnHidden(2, narrow);
    m_table->setColumnHidden(3, narrow);
}

void StoragePage::updateDetails()
{
    const auto *disk = selectedDisk();
    if (!disk) {
        m_details->setText(QStringLiteral("No disk selected."));
        return;
    }
    QStringList parts;
    for (const auto &partition : disk->partitions) {
        parts.append(QStringLiteral("%1  %2  %3%4")
                         .arg(partition.path, partition.size, partition.type,
                              partition.mountpoint.isEmpty() ? QString()
                                                             : QStringLiteral("  mounted at ") + partition.mountpoint));
    }
    QString details = QStringLiteral("%1  |  %2  |  %3\n%4")
                          .arg(disk->path, disk->displayName(), disk->capacity(),
                               parts.isEmpty() ? QStringLiteral("No existing partitions.")
                                               : QStringLiteral("Existing partitions: ") + parts.join(QStringLiteral("; ")));
    if (!disk->eligible)
        details += QStringLiteral("\nStatus: ") + disk->status;
    m_details->setText(details);
}

AccountPage::AccountPage(QWidget *parent) : Page(parent)
{
    auto *form = new QFormLayout;
    form->setHorizontalSpacing(20);
    form->setVerticalSpacing(12);
    form->setFieldGrowthPolicy(QFormLayout::ExpandingFieldsGrow);

    m_username = new QLineEdit;
    m_username->setMaxLength(31);
    m_hostname = new QLineEdit(QStringLiteral("silen"));
    m_hostname->setMaxLength(63);
    m_password = new QLineEdit;
    m_password->setEchoMode(QLineEdit::Password);
    m_confirm = new QLineEdit;
    m_confirm->setEchoMode(QLineEdit::Password);

    form->addRow(QStringLiteral("Username"), m_username);
    form->addRow(QStringLiteral("Hostname"), m_hostname);
    form->addRow(QStringLiteral("Password"), m_password);
    form->addRow(QStringLiteral("Confirm password"), m_confirm);
    contentLayout()->addLayout(form);

    m_showPassword = new QCheckBox(QStringLiteral("Show passwords"));
    contentLayout()->addWidget(m_showPassword);

    auto *warning = new QLabel(QStringLiteral("Weak password. Try a longer one."));
    warning->setObjectName(QStringLiteral("Warning"));
    warning->setWordWrap(true);
    warning->hide();
    contentLayout()->addWidget(warning);
    connect(m_password, &QLineEdit::textChanged, warning, [warning](const QString &password) {
        const auto letters = password.toUcs4();
        if (letters.isEmpty()) {
            warning->hide();
            return;
        }
        const bool repeated = std::all_of(letters.begin(), letters.end(), [&](char32_t letter) {
            return letter == letters.first();
        });
        static const QStringList common{"password", "password1", "12345678", "123456789", "qwerty123"};
        warning->setVisible(letters.size() < 8 || repeated || common.contains(password, Qt::CaseInsensitive));
    });

    auto *note = new QLabel(QStringLiteral("This account can use sudo through the silen-admin group."));
    note->setObjectName(QStringLiteral("Muted"));
    note->setWordWrap(true);
    contentLayout()->addWidget(note);
    contentLayout()->addStretch();

    connect(m_showPassword, &QCheckBox::toggled, this, [this](bool visible) {
        const auto mode = visible ? QLineEdit::Normal : QLineEdit::Password;
        m_password->setEchoMode(mode);
        m_confirm->setEchoMode(mode);
    });
    for (auto *edit : {m_username, m_hostname, m_password, m_confirm}) {
        connect(edit, &QLineEdit::textChanged, this, [this] { clearError(); });
    }
}

QString AccountPage::title() const
{
    return QStringLiteral("Create your user");
}

QString AccountPage::subtitle() const
{
    return QStringLiteral("Use this account to sign in and manage your system.");
}

bool AccountPage::validate()
{
    QString problem = validateUsername(m_username->text());
    if (problem.isEmpty())
        problem = validateHostname(m_hostname->text());
    if (problem.isEmpty())
        problem = validatePassword(m_password->text(), m_confirm->text());
    if (!problem.isEmpty()) {
        setError(problem);
        return false;
    }
    clearError();
    return true;
}

QWidget *AccountPage::initialFocus()
{
    return m_username;
}

void AccountPage::setValues(const InstallerState &state)
{
    m_username->setText(state.username);
    m_hostname->setText(state.hostname);
    m_password->setText(state.password);
    m_confirm->setText(state.passwordConfirm);
}

void AccountPage::applyTo(InstallerState &state) const
{
    state.username = m_username->text();
    state.hostname = m_hostname->text();
    state.password = m_password->text();
    state.passwordConfirm = m_confirm->text();
}

void AccountPage::clearSecrets()
{
    m_password->clear();
    m_confirm->clear();
    m_showPassword->setChecked(false);
}

DesktopPage::DesktopPage(const QString &profile, QWidget *parent)
    : Page(parent), m_profile(profile)
{
    if (profile != QStringLiteral("hyprland")) {
        m_choice = QStringLiteral("image");
        auto *fixed = new QLabel(QStringLiteral("This image installs its own desktop."));
        fixed->setWordWrap(true);
        contentLayout()->addWidget(fixed);
        contentLayout()->addStretch();
        return;
    }

    m_end4Available = QFileInfo::exists(QStringLiteral("/usr/share/silen/hyprland/end-4/READY"));
    m_choice = m_end4Available ? QStringLiteral("end4") : QStringLiteral("fresh");

    m_end4 = new QRadioButton(QStringLiteral("end-4"));
    m_fresh = new QRadioButton(QStringLiteral("Fresh Hyprland"));
    auto *group = new QButtonGroup(this);
    group->setExclusive(true);
    group->addButton(m_end4);
    group->addButton(m_fresh);
    m_end4->setChecked(m_choice == QStringLiteral("end4"));
    m_fresh->setChecked(m_choice == QStringLiteral("fresh"));
    m_end4->setEnabled(m_end4Available);

    auto *end4Note = new QLabel(m_end4Available
        ? QStringLiteral("Use the live desktop with Quickshell and end-4 shortcuts.")
        : QStringLiteral("This image does not include end-4."));
    end4Note->setWordWrap(true);
    end4Note->setObjectName(QStringLiteral("Muted"));
    auto *freshNote = new QLabel(QStringLiteral(
        "Kitty, Fuzzel, Yambar and basic shortcuts. No Quickshell session."));
    freshNote->setWordWrap(true);
    freshNote->setObjectName(QStringLiteral("Muted"));

    contentLayout()->addSpacing(12);
    contentLayout()->addWidget(m_end4);
    contentLayout()->addWidget(end4Note);
    contentLayout()->addSpacing(10);
    contentLayout()->addWidget(m_fresh);
    contentLayout()->addWidget(freshNote);
    contentLayout()->addStretch();

    const auto choose = [this](const QString &choice) {
        if (m_choice == choice)
            return;
        m_choice = choice;
        clearError();
        emit selectionChanged();
    };
    connect(m_end4, &QRadioButton::toggled, this, [choose](bool checked) {
        if (checked)
            choose(QStringLiteral("end4"));
    });
    connect(m_fresh, &QRadioButton::toggled, this, [choose](bool checked) {
        if (checked)
            choose(QStringLiteral("fresh"));
    });
}

QString DesktopPage::title() const
{
    return QStringLiteral("Hyprland");
}

QString DesktopPage::subtitle() const
{
    if (m_profile != QStringLiteral("hyprland"))
        return QStringLiteral("The desktop comes from the image.");
    return QStringLiteral("Choose a configuration for your account.");
}

bool DesktopPage::validate()
{
    if (m_profile != QStringLiteral("hyprland"))
        return true;
    if (m_choice == QStringLiteral("end4") && !m_end4Available) {
        setError(QStringLiteral("The end-4 desktop is not on this image."));
        return false;
    }
    if (m_choice != QStringLiteral("end4") && m_choice != QStringLiteral("fresh")) {
        setError(QStringLiteral("Choose a Hyprland configuration."));
        return false;
    }
    clearError();
    return true;
}

QWidget *DesktopPage::initialFocus()
{
    if (m_fresh && m_fresh->isChecked())
        return m_fresh;
    if (m_end4 && m_end4->isEnabled())
        return m_end4;
    return m_fresh;
}

bool DesktopPage::canContinue() const
{
    if (m_profile != QStringLiteral("hyprland"))
        return true;
    if (m_choice == QStringLiteral("fresh"))
        return true;
    return m_choice == QStringLiteral("end4") && m_end4Available;
}

void DesktopPage::applyTo(InstallerState &state) const
{
    state.desktopConfig = m_choice;
}

ReviewPage::ReviewPage(QWidget *parent) : Page(parent)
{
    addSection(QStringLiteral("Settings"));
    m_summary = new QLabel;
    m_summary->setTextFormat(Qt::PlainText);
    m_summary->setWordWrap(true);
    contentLayout()->addWidget(m_summary);

    addSection(QStringLiteral("Storage layout"));
    auto *layoutNote = new QLabel(
        QStringLiteral("The whole selected disk becomes a GPT disk with two new partitions. "
                       "Existing data and partition tables are erased."));
    layoutNote->setObjectName(QStringLiteral("Muted"));
    layoutNote->setWordWrap(true);
    contentLayout()->addWidget(layoutNote);

    m_partitions = new QTableWidget(2, 4);
    m_partitions->setHorizontalHeaderLabels({QStringLiteral("Partition"), QStringLiteral("Filesystem"),
                                             QStringLiteral("Size"), QStringLiteral("Mount point")});
    m_partitions->verticalHeader()->hide();
    m_partitions->setEditTriggers(QAbstractItemView::NoEditTriggers);
    m_partitions->setSelectionMode(QAbstractItemView::NoSelection);
    m_partitions->setFocusPolicy(Qt::NoFocus);
    m_partitions->setMaximumHeight(105);
    m_partitions->horizontalHeader()->setSectionResizeMode(QHeaderView::Stretch);
    const QStringList partitionRows[] = {
        {QStringLiteral("1  EFI system"), QStringLiteral("FAT32"), QStringLiteral("1 GiB"), QStringLiteral("/boot/efi")},
        {QStringLiteral("2  Silen root"), QStringLiteral("ext4"), QStringLiteral("Remaining space"), QStringLiteral("/")}};
    for (int row = 0; row < 2; ++row) {
        for (int column = 0; column < 4; ++column) {
            auto *item = new QTableWidgetItem(partitionRows[row].at(column));
            m_partitions->setItem(row, column, item);
        }
    }
    contentLayout()->addWidget(m_partitions);

    m_diskWarning = new QLabel;
    m_diskWarning->setObjectName(QStringLiteral("Warning"));
    m_diskWarning->setWordWrap(true);
    contentLayout()->addWidget(m_diskWarning);

    addSection(QStringLiteral("Confirm erasure"));
    auto *instruction = new QLabel(
        QStringLiteral("Type the line below to enable Install."));
    instruction->setWordWrap(true);
    instruction->setObjectName(QStringLiteral("Muted"));
    contentLayout()->addWidget(instruction);

    m_confirmationText = new QLabel;
    m_confirmationText->setObjectName(QStringLiteral("ConfirmText"));
    m_confirmationText->setTextInteractionFlags(Qt::TextSelectableByMouse | Qt::TextSelectableByKeyboard);
    m_confirmationText->setWordWrap(true);
    contentLayout()->addWidget(m_confirmationText);

    m_confirmation = new QLineEdit;
    m_confirmation->setPlaceholderText(QStringLiteral("Type the confirmation text"));
    m_confirmation->setClearButtonEnabled(true);
    contentLayout()->addWidget(m_confirmation);

    contentLayout()->addStretch();

    connect(m_confirmation, &QLineEdit::textChanged, this, [this] {
        clearError();
        updateInstallState();
        emit confirmationChanged();
    });
    connect(m_confirmation, &QLineEdit::returnPressed, this, [this] {
        if (!m_ready)
            setError(QStringLiteral("Type the confirmation text exactly as shown."));
    });
}

QString ReviewPage::title() const
{
    return QStringLiteral("Review your settings");
}

QString ReviewPage::subtitle() const
{
    return QStringLiteral("");
}

bool ReviewPage::validate()
{
    if (m_diskPath.isEmpty()) {
        setError(QStringLiteral("No installation disk is selected."));
        return false;
    }
    if (confirmation() != expectedConfirmation()) {
        setError(QStringLiteral("The confirmation does not match. Type %1 exactly.").arg(expectedConfirmation()));
        return false;
    }
    if (!m_ready) {
        setError(QStringLiteral("The confirmation does not match the selected disk."));
        return false;
    }
    clearError();
    return true;
}

QWidget *ReviewPage::initialFocus()
{
    return m_confirmation;
}

bool ReviewPage::canContinue() const
{
    return m_ready;
}

void ReviewPage::setState(const InstallerState &state)
{
    const QString disk = state.diskPath;
    const bool diskChanged = disk != m_diskPath || state.diskSequence != m_diskSequence;
    m_diskPath = disk;
    m_diskSequence = state.diskSequence;
    const auto *selected = state.selectedDisk();
    const QString model = selected ? selected->displayName() : QStringLiteral("Unknown");
    const QString capacity = selected ? selected->capacity() : QStringLiteral("Unknown");

    m_summary->setText(QStringLiteral("Language:  %1\n"
                                      "Formats:   %2\n"
                                      "Keyboard:  %3\n"
                                      "Timezone:  %4\n"
                                      "Disk:      %5 (%6, %7)\n"
                                      "User:      %8 on %9\n"
                                      "Desktop:   %10\n"
                                      "Boot:      UEFI with GRUB and dracut\n"
                                      "Packages:  SPK with the signed Silen repository")
                           .arg(state.language, state.locale, state.keyboardName, state.timezone,
                                disk.isEmpty() ? QStringLiteral("Not selected") : disk, model, capacity,
                                state.username, state.hostname, profileName(state.profile)));
    if (state.profile == QStringLiteral("hyprland")) {
        const QString configuration = state.desktopConfig == QStringLiteral("end4")
            ? QStringLiteral("Keep end-4 desktop")
            : QStringLiteral("Fresh Hyprland");
        m_summary->setText(m_summary->text() + QStringLiteral("\nConfiguration:  %1").arg(configuration));
    }
    m_diskWarning->setText(disk.isEmpty()
                               ? QStringLiteral("No disk is selected.")
                               : QStringLiteral("All data on %1 will be erased.").arg(disk));
    m_confirmationText->setText(expectedConfirmation().isEmpty() ? QStringLiteral("No disk selected")
                                                                 : expectedConfirmation());
    if (diskChanged)
        m_confirmation->clear();
    updateInstallState();
    if (m_ready)
        clearError();
    emit confirmationChanged();
}

QString ReviewPage::confirmation() const
{
    return m_confirmation->text();
}

QString ReviewPage::expectedConfirmation() const
{
    if (m_diskPath.isEmpty())
        return {};
    return QStringLiteral("ERASE ") + m_diskPath;
}

void ReviewPage::updateInstallState()
{
    m_ready = !m_diskPath.isEmpty() && confirmation() == expectedConfirmation();
}

ProgressPage::ProgressPage(QWidget *parent) : Page(parent)
{
    m_status = new QLabel(QStringLiteral("Waiting to start."));
    m_status->setWordWrap(true);
    contentLayout()->addWidget(m_status);

    m_stage = new QLabel(QStringLiteral(""));
    m_stage->setObjectName(QStringLiteral("Muted"));
    m_stage->setWordWrap(true);
    contentLayout()->addWidget(m_stage);

    m_progress = new QProgressBar;
    m_progress->setRange(0, 1);
    m_progress->setValue(0);
    m_progress->setTextVisible(false);
    contentLayout()->addWidget(m_progress);

    m_details = new QToolButton;
    m_details->setText(QStringLiteral("Show installation log"));
    m_details->setCheckable(true);
    m_details->setChecked(false);
    contentLayout()->addWidget(m_details, 0, Qt::AlignLeft);

    m_log = new QPlainTextEdit;
    m_log->setReadOnly(true);
    m_log->setLineWrapMode(QPlainTextEdit::WidgetWidth);
    m_log->setMaximumBlockCount(6000);
    m_log->setMinimumHeight(170);
    m_log->setFont(QFontDatabase::systemFont(QFontDatabase::FixedFont));
    m_log->hide();
    contentLayout()->addWidget(m_log);

    m_back = new QPushButton(QStringLiteral("Back to review"));

    m_back->hide();
    contentLayout()->addWidget(m_back, 0, Qt::AlignLeft);
    contentLayout()->addStretch();

    connect(m_details, &QToolButton::toggled, this, [this](bool expanded) {
        m_log->setVisible(expanded);
        m_details->setText(expanded ? QStringLiteral("Hide installation log")
                                    : QStringLiteral("Show installation log"));
    });
    connect(m_back, &QPushButton::clicked, this, &ProgressPage::backRequested);
}

QString ProgressPage::title() const
{
    return QStringLiteral("Installing Silen");
}

QString ProgressPage::subtitle() const
{
    return QStringLiteral("Keep your computer on until installation finishes.");
}

QWidget *ProgressPage::initialFocus()
{
    return m_details;
}

void ProgressPage::begin(int totalStages)
{
    reset();
    m_progress->setRange(0, qMax(1, totalStages));
    m_progress->setValue(0);
    m_status->setText(QStringLiteral("Starting installation…"));
    m_status->setObjectName(QString());
    repolish(m_status);
}

void ProgressPage::setStage(int stage, int total, const QString &label)
{
    if (total > 0)
        m_progress->setRange(0, total);
    m_progress->setValue(qBound(0, stage, m_progress->maximum()));
    m_stage->setText(QStringLiteral("Stage %1 of %2: %3").arg(stage).arg(total).arg(label));
    m_status->setText(QStringLiteral("Installing Silen Linux…"));
}

void ProgressPage::appendLog(const QString &line)
{
    m_log->appendPlainText(line);
}

void ProgressPage::finishSuccess(const QString &message)
{
    m_progress->setValue(m_progress->maximum());
    m_status->setText(QStringLiteral("Installation complete."));
    m_status->setObjectName(QStringLiteral("Success"));
    repolish(m_status);
    m_stage->setText(message);
    m_details->setChecked(true);
    m_details->setEnabled(false);
}

void ProgressPage::finishFailure(const QString &message)
{
    m_failed = true;
    m_status->setText(QStringLiteral("Installation failed."));
    m_status->setObjectName(QStringLiteral("Error"));
    repolish(m_status);
    m_stage->setText(message);
    setError(message);
    m_details->setChecked(true);
    m_back->show();
}

void ProgressPage::reset()
{
    m_failed = false;
    clearError();
    m_log->clear();
    m_log->hide();
    m_details->setChecked(false);
    m_details->setEnabled(true);
    m_details->setText(QStringLiteral("Show installation log"));
    m_back->hide();
    m_stage->setText(QStringLiteral(""));
    m_status->setObjectName(QString());
    repolish(m_status);
}

CompletionPage::CompletionPage(QWidget *parent) : Page(parent)
{
    m_details = new QLabel;
    m_details->setObjectName(QStringLiteral("Muted"));
    m_details->setWordWrap(true);
    contentLayout()->addWidget(m_details);

    m_reboot = new QPushButton(QStringLiteral("Reboot now"));
    m_reboot->setObjectName(QStringLiteral("primary"));
    contentLayout()->addWidget(m_reboot, 0, Qt::AlignLeft);
    contentLayout()->addStretch();

    connect(m_reboot, &QPushButton::clicked, this, &CompletionPage::rebootRequested);
}

QString CompletionPage::title() const
{
    return QStringLiteral("Silen Linux is installed");
}

QString CompletionPage::subtitle() const
{
    return QStringLiteral("Remove the installation drive and reboot.");
}

QWidget *CompletionPage::initialFocus()
{
    return m_reboot;
}

void CompletionPage::setDetails(const QString &user, const QString &hostname, const QString &disk)
{
    m_details->setText(QStringLiteral("Account: %1 on %2\nDisk: %3")
                           .arg(user, hostname, disk));
}
