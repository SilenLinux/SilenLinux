#include "region.h"

#include <QDialog>
#include <QDialogButtonBox>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QLineEdit>
#include <QProcess>
#include <QListWidget>
#include <QLocale>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimeZone>
#include <QVBoxLayout>
#include <QXmlStreamReader>

#include <algorithm>

namespace {
QStringList readLines(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return QString::fromUtf8(file.readAll()).split('\n', Qt::SkipEmptyParts);
}

bool includes(const QList<RegionChoice> &choices, const QString &id)
{
    return std::any_of(choices.begin(), choices.end(), [&](const RegionChoice &choice) {
        return choice.id == id;
    });
}

void sortChoices(QList<RegionChoice> &choices)
{
    std::sort(choices.begin(), choices.end(), [](const RegionChoice &a, const RegionChoice &b) {
        return a.label.localeAwareCompare(b.label) < 0;
    });
}

RegionChoice readKeyboardEntry(QXmlStreamReader &xml)
{
    RegionChoice entry;
    while (xml.readNextStartElement()) {
        if (xml.name() == QStringLiteral("name"))
            entry.id = xml.readElementText();
        else if (xml.name() == QStringLiteral("description"))
            entry.label = xml.readElementText();
        else
            xml.skipCurrentElement();
    }
    return entry;
}

QString keyboardConfigPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) +
           QStringLiteral("/cosmic/com.system76.CosmicComp/v1/xkb_config");
}

QString desktopEdition()
{
    QFile file(QStringLiteral("/usr/share/silen/desktop"));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    const auto value = QString::fromUtf8(file.readAll()).trimmed().toLower();
    return value == QStringLiteral("umbriel") || value == QStringLiteral("niri")
                   || value == QStringLiteral("hyprland")
               ? value : QString();
}

bool runTool(const QString &program, const QStringList &arguments)
{
    QProcess process;
    process.start(program, arguments);
    return process.waitForStarted(3000) && process.waitForFinished(5000)
           && process.exitStatus() == QProcess::NormalExit && process.exitCode() == 0;
}

bool writeLiveKeyboardFile(const QString &layout, const QString &variant)
{
    static const QRegularExpression safe(QStringLiteral("^[A-Za-z0-9_-]*$"));
    if (!safe.match(layout).hasMatch() || !safe.match(variant).hasMatch())
        return false;
    QProcess process;
    process.start(QStringLiteral("/usr/bin/sudo"), {QStringLiteral("-n"), QStringLiteral("/usr/bin/tee"),
                                            QStringLiteral("/etc/profile.d/keyboard.sh")});
    if (!process.waitForStarted(3000))
        return false;
    const QByteArray content = QStringLiteral("export XKB_DEFAULT_LAYOUT=%1\nexport XKB_DEFAULT_VARIANT=%2\n")
                                   .arg(layout, variant).toUtf8();
    process.write(content);
    process.closeWriteChannel();
    if (!process.waitForFinished(5000) || process.exitStatus() != QProcess::NormalExit
        || process.exitCode() != 0)
        return false;
    return runTool(QStringLiteral("/usr/bin/sudo"), {QStringLiteral("-n"), QStringLiteral("/usr/bin/chmod"),
                                             QStringLiteral("0644"), QStringLiteral("/etc/profile.d/keyboard.sh")});
}
}

void RegionButton::setChoice(const RegionChoice &choice)
{
    setProperty("choice", choice.id);
    setToolTip(choice.label);
    setText(fontMetrics().elidedText(choice.label, Qt::ElideRight, qMax(100, width() - 38)));
}

void RegionButton::resizeEvent(QResizeEvent *event)
{
    QPushButton::resizeEvent(event);
    if (!toolTip().isEmpty())
        setText(fontMetrics().elidedText(toolTip(), Qt::ElideRight, width() - 38));
}

QList<RegionChoice> localeChoices()
{
    QList<RegionChoice> choices{{QStringLiteral("C.UTF-8"), QStringLiteral("English (C.UTF-8)"),
                                 QStringLiteral("English C.UTF-8 default")}};
    for (const auto &line : readLines(QStringLiteral("/usr/share/silen/installer-locales"))) {
        const auto id = line.section('\t', 0, 0);
        const QLocale locale(id.section('.', 0, 0));
        const auto language = QLocale::languageToString(locale.language());
        const auto country = QLocale::territoryToString(locale.territory());
        const auto label = locale.language() == QLocale::C
                               ? id : QStringLiteral("%1 (%2) · %3").arg(language, country, id);
        choices.append({id, label, label + ' ' + locale.nativeLanguageName() + ' ' + locale.nativeTerritoryName()});
    }
    sortChoices(choices);
    return choices;
}

QString systemLocale(const QList<RegionChoice> &choices, const char *category)
{
    for (const auto variable : {"LC_ALL", category, "LANG"}) {
        const QString value = qEnvironmentVariable(variable);
        if (includes(choices, value))
            return value;
    }
    const auto value = QLocale::system().name() + QStringLiteral(".UTF-8");
    return includes(choices, value) ? value : QStringLiteral("C.UTF-8");
}

QList<RegionChoice> timezoneChoices()
{
    const QString prefix = QStringLiteral("/usr/share/zoneinfo/");
    QHash<QString, QString> countries;
    for (const auto &line : readLines(prefix + QStringLiteral("iso3166.tab"))) {
        if (!line.startsWith('#'))
            countries.insert(line.section('\t', 0, 0), line.section('\t', 1, 1));
    }

    QList<RegionChoice> choices{{QStringLiteral("UTC"), QStringLiteral("UTC"),
                                QStringLiteral("UTC Etc/UTC Coordinated Universal Time GMT")}};
    for (const auto &line : readLines(prefix + QStringLiteral("zone.tab"))) {
        const auto fields = line.split('\t');
        if (line.startsWith('#') || fields.size() < 3)
            continue;
        const QString &id = fields.at(2);
        auto city = id.section('/', -1).replace('_', ' ');
        const auto country = countries.value(fields.at(0), fields.at(0));
        auto label = QStringLiteral("%1, %2").arg(city, country);
        choices.append({id, label, label + ' ' + id + ' ' + fields.value(3)});
    }
    sortChoices(choices);
    return choices;
}

QString suggestTimezone(const QList<RegionChoice> &choices)
{
    const QString zone = QString::fromUtf8(QTimeZone::systemTimeZoneId());
    if (zone != QStringLiteral("UTC") && includes(choices, zone))
        return zone;

    const auto country = QLocale::system().name().section('_', 1, 1);
    QStringList candidates;
    for (const auto &line : readLines(QStringLiteral("/usr/share/zoneinfo/zone1970.tab"))) {
        if (line.startsWith('#') || country.isEmpty())
            continue;
        const auto zoneId = line.section('\t', 2, 2);
        if (line.section('\t', 0, 0).section(',', 0, 0) == country && includes(choices, zoneId))
            candidates.append(zoneId);
    }
    return candidates.size() == 1 ? candidates.first() : QStringLiteral("UTC");
}

QList<RegionChoice> keyboardChoices()
{
    QFile rules(QStringLiteral("/usr/share/xkeyboard-config-2/rules/evdev.xml"));
    if (!rules.exists())
        rules.setFileName(QStringLiteral("/usr/share/X11/xkb/rules/evdev.xml"));
    if (!rules.open(QIODevice::ReadOnly))
        return {};

    QList<RegionChoice> choices;
    QXmlStreamReader xml(&rules);
    while (!xml.atEnd()) {
        xml.readNext();
        if (!xml.isStartElement() || xml.name() != QStringLiteral("layout"))
            continue;

        RegionChoice layout;
        QList<RegionChoice> variants;
        while (xml.readNextStartElement()) {
            if (xml.name() == QStringLiteral("configItem")) {
                layout = readKeyboardEntry(xml);
            } else if (xml.name() == QStringLiteral("variantList")) {
                while (xml.readNextStartElement()) {
                    if (xml.name() == QStringLiteral("variant") && xml.readNextStartElement() &&
                        xml.name() == QStringLiteral("configItem")) {
                        variants.append(readKeyboardEntry(xml));
                        xml.skipCurrentElement();
                    } else {
                        xml.skipCurrentElement();
                    }
                }
            } else {
                xml.skipCurrentElement();
            }
        }
        if (layout.id.isEmpty())
            continue;
        layout.search = layout.label + ' ' + layout.id;
        choices.append(layout);
        for (auto &variant : variants) {
            if (variant.id.isEmpty())
                continue;
            variant.id.prepend(layout.id + '+');
            variant.search = layout.search + ' ' + variant.label + ' ' + variant.id;
            choices.append(variant);
        }
    }
    sortChoices(choices);
    return choices;
}

QString systemKeyboard(const QList<RegionChoice> &choices)
{
    QString layout;
    QString variant;
    if (desktopEdition().isEmpty()) {
        const auto config = readLines(keyboardConfigPath()).join(' ');
        static const QRegularExpression layoutField(QStringLiteral(R"re(\blayout:\s*"([^"]*)")re"));
        static const QRegularExpression variantField(QStringLiteral(R"re(\bvariant:\s*"([^"]*)")re"));
        layout = layoutField.match(config).captured(1).section(',', 0, 0);
        variant = variantField.match(config).captured(1).section(',', 0, 0);
    } else {
        const auto file = readLines(QStringLiteral("/etc/profile.d/keyboard.sh")).join('\n');
        static const QRegularExpression layoutLine(
            QStringLiteral(R"re((?:^|\n)\s*(?:export\s+)?XKB_DEFAULT_LAYOUT=["']?([^"'\s]*)["']?)re"));
        static const QRegularExpression variantLine(
            QStringLiteral(R"re((?:^|\n)\s*(?:export\s+)?XKB_DEFAULT_VARIANT=["']?([^"'\s]*)["']?)re"));
        layout = layoutLine.match(file).captured(1);
        variant = variantLine.match(file).captured(1);
        if (layout.isEmpty())
            layout = qEnvironmentVariable("XKB_DEFAULT_LAYOUT");
        if (variant.isEmpty())
            variant = qEnvironmentVariable("XKB_DEFAULT_VARIANT");
    }
    const auto id = variant.isEmpty() ? layout : layout + '+' + variant;
    return includes(choices, id) ? id : QStringLiteral("us");
}

bool applyLiveKeyboard(const QString &id)
{
    if (!QFileInfo::exists(QStringLiteral("/usr/share/silen/live-profile")))
        return true;

    const auto parts = id.split('+');
    const auto layout = parts.value(0);
    const auto variant = parts.value(1);
    const auto edition = desktopEdition();
    if (edition.isEmpty()) {
        const auto path = keyboardConfigPath();
        if (!QDir().mkpath(QFileInfo(path).path()))
            return false;
        QSaveFile file(path);
        const auto config = QStringLiteral("(rules: \"evdev\", model: \"\", layout: \"%1\", variant: \"%2\", options: None)\n")
                                .arg(layout, variant).toUtf8();
        return file.open(QIODevice::WriteOnly) && file.write(config) == config.size() && file.commit();
    }
    if (!writeLiveKeyboardFile(layout, variant))
        return false;
    if (edition == QStringLiteral("hyprland")) {
        QProcess process;
        process.start(QStringLiteral("hyprctl"), {QStringLiteral("eval"),
            QStringLiteral("hl.config({ input = { kb_layout = '%1', kb_variant = '%2' } })")
                .arg(layout, variant)});
        return process.waitForStarted(3000) && process.waitForFinished(5000)
               && process.exitStatus() == QProcess::NormalExit && process.exitCode() == 0
               && process.readAllStandardOutput().trimmed() == "ok";
    }
    if (edition == QStringLiteral("umbriel")) {
        const auto tomlString = [](const QString &value) {
            auto escaped = value;
            escaped.replace('\\', QStringLiteral("\\\\")).replace('"', QStringLiteral("\\\""));
            return QStringLiteral("\"%1\"").arg(escaped);
        };
        return runTool(QStringLiteral("/usr/bin/umbriel"),
                       {QStringLiteral("msg"), QStringLiteral("config"), QStringLiteral("set"),
                        QStringLiteral("input.keyboard.layout"), tomlString(layout)})
               && runTool(QStringLiteral("/usr/bin/umbriel"),
                          {QStringLiteral("msg"), QStringLiteral("config"), QStringLiteral("set"),
                           QStringLiteral("input.keyboard.variant"), tomlString(variant)});
    }
    // Niri cannot replace its keyboard layout at runtime. The saved profile
    // applies on the next session; installation always writes it for boot.
    return true;
}

RegionChoice chooseRegion(QWidget *parent, const QString &title, const QString &placeholder,
                          const QList<RegionChoice> &choices, const QString &selected)
{
    QDialog dialog(parent);
    dialog.setWindowTitle(title);
    auto *layout = new QVBoxLayout(&dialog);
    auto *search = new QLineEdit;
    search->setPlaceholderText(placeholder);
    search->setAccessibleName(placeholder);
    layout->addWidget(search);
    auto *list = new QListWidget;
    list->setTextElideMode(Qt::ElideRight);
    layout->addWidget(list);
    auto *actions = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel);
    auto *select = actions->button(QDialogButtonBox::Ok);
    select->setText(QStringLiteral("Select"));
    select->setDefault(true);
    layout->addWidget(actions);
    const auto filter = [&] {
        list->clear();
        const auto words = search->text().simplified().split(' ', Qt::SkipEmptyParts);
        for (qsizetype i = 0; i < choices.size(); ++i) {
            const auto &choice = choices.at(i);
            if (!std::all_of(words.begin(), words.end(), [&](const QString &word) {
                return choice.search.contains(word, Qt::CaseInsensitive);
            }))
                continue;
            auto *item = new QListWidgetItem(choice.label, list);
            item->setToolTip(choice.search);
            item->setData(Qt::UserRole, i);
            if (choice.id == selected && words.isEmpty())
                list->setCurrentItem(item);
        }
        if (!list->currentItem() && list->count())
            list->setCurrentRow(0);
        if (list->currentItem())
            list->scrollToItem(list->currentItem());
        select->setEnabled(list->currentItem());
    };
    QObject::connect(search, &QLineEdit::textChanged, &dialog, filter);
    QObject::connect(actions, &QDialogButtonBox::accepted, &dialog, &QDialog::accept);
    QObject::connect(actions, &QDialogButtonBox::rejected, &dialog, &QDialog::reject);
    QObject::connect(list, &QListWidget::itemDoubleClicked, &dialog, &QDialog::accept);
    filter();
    dialog.resize(qMin(520, parent->window()->width() - 36), qMin(420, parent->window()->height() - 36));
    search->setFocus();
    if (dialog.exec() == QDialog::Accepted && list->currentItem())
        return choices.at(list->currentItem()->data(Qt::UserRole).toLongLong());
    return {};
}
