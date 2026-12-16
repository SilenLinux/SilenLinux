#pragma once

#include <QList>
#include <QPushButton>
#include <QString>

struct RegionChoice {
    QString id;
    QString label;
    QString search;
};

class RegionButton : public QPushButton {
public:
    void setChoice(const RegionChoice &choice);

protected:
    void resizeEvent(QResizeEvent *event) override;
};

QList<RegionChoice> localeChoices();
QList<RegionChoice> keyboardChoices();
QList<RegionChoice> timezoneChoices();
QString systemLocale(const QList<RegionChoice> &choices, const char *category);
QString systemKeyboard(const QList<RegionChoice> &choices);
QString suggestTimezone(const QList<RegionChoice> &choices);
bool applyLiveKeyboard(const QString &id);
RegionChoice chooseRegion(QWidget *parent, const QString &title, const QString &placeholder,
                          const QList<RegionChoice> &choices, const QString &selected);
