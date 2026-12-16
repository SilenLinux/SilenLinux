#include "theme.h"

QString silenStyleSheet()
{
    return QStringLiteral(R"(
QWidget {
    background: #111417;
    color: #e7ebee;
    font-family: "Noto Sans", "DejaVu Sans", sans-serif;
    font-size: 14px;
}
QDialog, QMainWindow { background: #111417; }
QWidget#Sidebar { background: #0c0f11; border-right: 1px solid #232a30; }
QWidget#Content { background: #111417; }
QWidget#Footer { background: #0f1214; border-top: 1px solid #232a30; }
QWidget#Card { background: #161b1f; border: 1px solid #28313a; }
QLabel { background: transparent; }
QLabel#BrandTitle { color: #f3f6f8; font-size: 18px; font-weight: 600; }
QLabel#BrandSub { color: #7f8b95; font-size: 12px; }
QLabel#PageTitle { color: #f3f6f8; font-size: 26px; font-weight: 600; }
QLabel#PageSub { color: #9ba6b0; font-size: 14px; }
QLabel#SectionTitle { color: #cbd4db; font-size: 15px; font-weight: 600; }
QLabel#Muted { color: #8f9aa4; }
QLabel#Hint { color: #7f8b95; font-size: 12px; }
QLabel#Warning { color: #d8b477; }
QLabel#Error { color: #e09a9a; background: #241618; border: 1px solid #5a3236; padding: 8px; }
QLabel#Success { color: #a9d4b4; }
QLabel#ConfirmText { color: #f0d9a6; background: #1c1a15; border: 1px solid #4a422c; padding: 10px; font-family: "DejaVu Sans Mono", monospace; }
QLabel#DiskWarning { color: #d8b477; border-left: 2px solid #8a6b34; padding-left: 10px; }
QFrame#Rule { background: #28313a; max-height: 1px; border: none; }

QPushButton {
    background: #1c2228;
    color: #dfe6eb;
    border: 1px solid #38434d;
    padding: 8px 18px;
    min-height: 18px;
}
QPushButton:hover { background: #253039; border-color: #52677a; }
QPushButton:pressed { background: #2e3d49; border-color: #6f8fae; }
QPushButton:focus { border: 1px solid #a9c4dd; }
QPushButton:disabled { background: #15191c; border-color: #242b31; color: #59636b; }
QPushButton#primary { background: #34495c; border-color: #5d7f9e; color: #f4f8fb; font-weight: 600; }
QPushButton#primary:hover { background: #3d5670; border-color: #7c9fbe; }
QPushButton#primary:pressed { background: #2a3d4f; }
QPushButton#primary:focus { border: 1px solid #b7d0e5; }
QPushButton#primary:disabled { background: #1a2127; border-color: #2a343d; color: #5c6873; }
QPushButton#danger { background: #4a2b2b; border-color: #7d4646; }
QPushButton#danger:hover { background: #5b3434; }
QPushButton#danger:focus { border: 1px solid #d29a9a; }
QPushButton#flat { background: transparent; border: none; padding: 4px 6px; color: #9fb0be; }
QPushButton#flat:hover { color: #e7eef4; text-decoration: underline; }
QPushButton#step { background: transparent; border: none; border-left: 2px solid transparent; padding: 7px 10px; text-align: left; color: #7e8a94; }
QPushButton#step:hover { background: #141a1e; color: #c9d4dd; }
QPushButton#step[active="true"] { background: #1a2229; border-left: 2px solid #84a5c4; color: #f0f4f7; }
QPushButton#step[done="true"] { color: #b9c8d3; }
QPushButton#step:disabled { color: #4b545b; }
QPushButton#step:focus { border-left: 2px solid #b7d0e5; }

QLineEdit, QComboBox, QPlainTextEdit, QTextEdit, QTableWidget, QListWidget {
    background: #0f1316;
    color: #e7ebee;
    border: 1px solid #2b343c;
    padding: 7px;
    selection-background-color: #3c556b;
    selection-color: #ffffff;
}
QLineEdit:hover, QComboBox:hover { border-color: #40505e; }
QLineEdit:focus, QComboBox:focus, QPlainTextEdit:focus, QTableWidget:focus, QListWidget:focus {
    border: 1px solid #a9c4dd;
}
QLineEdit:disabled, QComboBox:disabled { color: #59636b; background: #14181b; }
QComboBox QAbstractItemView {
    background: #14191d; color: #e7ebee; border: 1px solid #38434d;
    selection-background-color: #34495c;
}
QComboBox::drop-down { border: none; width: 22px; }
QComboBox::down-arrow { image: none; border-left: 4px solid transparent; border-right: 4px solid transparent; border-top: 6px solid #9fb0be; width: 0; height: 0; margin-right: 8px; }

QTableWidget { gridline-color: #222a31; alternate-background-color: #12161a; }
QTableWidget::item { padding: 6px; }
QTableWidget::item:selected { background: #34495c; color: #ffffff; }
QTableWidget::item:disabled { color: #66717a; }
QHeaderView::section { background: #171d22; color: #aebac5; border: none; border-bottom: 1px solid #2b343c; padding: 7px; font-weight: 600; }
QTableCornerButton::section { background: #171d22; border: none; }

QScrollArea { border: none; background: transparent; }
QScrollBar:vertical { background: #0f1214; width: 10px; margin: 0; }
QScrollBar::handle:vertical { background: #2f3b45; min-height: 30px; }
QScrollBar::handle:vertical:hover { background: #44576a; }
QScrollBar::add-line, QScrollBar::sub-line { height: 0; width: 0; }
QScrollBar::add-page, QScrollBar::sub-page { background: transparent; }
QScrollBar:horizontal { background: #0f1214; height: 10px; }
QScrollBar::handle:horizontal { background: #2f3b45; min-width: 30px; }

QProgressBar { background: #0f1316; border: 1px solid #2b343c; text-align: center; color: #dfe6eb; min-height: 20px; }
QProgressBar::chunk { background: #4a6d8c; }

QToolButton { background: transparent; border: 1px solid #2b343c; padding: 5px 10px; color: #b9c8d3; }
QToolButton:hover { background: #1c242a; border-color: #40505e; }
QToolButton:focus { border-color: #a9c4dd; }
QToolButton:pressed { background: #26323b; }

QGroupBox { border: 1px solid #28313a; margin-top: 12px; padding-top: 10px; }
QGroupBox::title { subcontrol-origin: margin; left: 10px; padding: 0 5px; color: #cbd4db; }

QCheckBox { spacing: 8px; }
QCheckBox::indicator { width: 15px; height: 15px; border: 1px solid #4a5763; background: #0f1316; }
QCheckBox::indicator:hover { border-color: #7c9fbe; }
QCheckBox::indicator:checked { background: #4a6d8c; border-color: #84a5c4; }
QCheckBox::indicator:focus { border-color: #b7d0e5; }

QToolTip { background: #1c242a; color: #e7ebee; border: 1px solid #40505e; padding: 4px; }
)");
}
