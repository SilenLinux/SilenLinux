#include "theme.h"

QString silenStyleSheet()
{
    return QStringLiteral(R"(
QWidget {
    background: #050607;
    color: #e7eaed;
    font-size: 14px;
}
QDialog, QMainWindow { background: #050607; }
QWidget#Sidebar { background: #0b0e11; border-right: 1px solid #1b2127; }
QWidget#Content { background: #050607; }
QWidget#Footer { background: #0b0e11; border-top: 1px solid #1b2127; }
QLabel { background: transparent; }
QLabel#BrandTitle { color: #e7eaed; font-size: 16px; font-weight: 600; }
QLabel#PageTitle { color: #e7eaed; font-size: 22px; font-weight: 600; }
QLabel#PageSub { color: #b6bdc5; font-size: 14px; }
QLabel#SectionTitle { color: #cbd4db; font-size: 15px; font-weight: 600; }
QLabel#Muted { color: #8d959e; }
QLabel#Hint { color: #8d959e; font-size: 12px; }
QLabel#Warning { color: #d8b477; }
QLabel#Error { color: #e09a9a; background: #241618; border: 1px solid #5a3236; padding: 8px; }
QLabel#Success { color: #a9d4b4; }
QLabel#ConfirmText { color: #f0d9a6; background: #1c1a15; border: 1px solid #4a422c; padding: 10px; font-family: "DejaVu Sans Mono", monospace; }
QLabel#DiskWarning { color: #d8b477; border-left: 2px solid #8a6b34; padding-left: 10px; }
QFrame#Rule { background: #1b2127; max-height: 1px; border: none; }

QPushButton, QLineEdit, QComboBox, QToolButton { border-radius: 2px; }
QPushButton {
    font-size: 13px;
    background: #0b0e11;
    color: #dfe6eb;
    border: 1px solid #2a323a;
    padding: 7px 16px;
    min-height: 18px;
}
QPushButton:hover { background: #253039; border-color: #52677a; }
QPushButton:pressed { background: #2e3d49; border-color: #6f8fae; }
QPushButton:focus { border: 1px solid #9db4c7; }
QPushButton:disabled { background: #15191c; border-color: #242b31; color: #59636b; }
QPushButton#primary { background: #e7eaed; border-color: #e7eaed; color: #050607; font-weight: 600; }
QPushButton#primary:hover { background: #d3dee7; border-color: #d3dee7; }
QPushButton#primary:pressed { background: #9db4c7; }
QPushButton#primary:focus { border-color: #9db4c7; }
QPushButton#primary:disabled { background: #1a2127; border-color: #2a343d; color: #5c6873; }
QPushButton#danger { background: #4a2b2b; border-color: #7d4646; }
QPushButton#danger:hover { background: #5b3434; }
QPushButton#danger:focus { border: 1px solid #d29a9a; }
QPushButton#flat { background: transparent; border: none; padding: 4px 6px; color: #9fb0be; }
QPushButton#flat:hover { color: #e7eef4; text-decoration: underline; }
QPushButton#step { background: transparent; border: none; border-left: 2px solid transparent; padding: 6px 10px; text-align: left; color: #7e8a94; }
QPushButton#step:hover { background: #141a1e; color: #c9d4dd; }
QPushButton#step[active="true"] { background: #11161b; border-left: 2px solid #9db4c7; color: #f0f4f7; }
QPushButton#step[done="true"] { color: #b9c8d3; }
QPushButton#step:disabled { color: #7a828c; }
QPushButton#step:focus { border-left: 2px solid #b7d0e5; }

QLineEdit, QComboBox, QPlainTextEdit, QTextEdit, QTableWidget, QListWidget {
    background: #0b0e11;
    color: #e7eaed;
    border: 1px solid #2a323a;
    padding: 7px;
    selection-background-color: #3c556b;
    selection-color: #ffffff;
}
QLineEdit:hover, QComboBox:hover { border-color: #40505e; }
QLineEdit:focus, QComboBox:focus, QPlainTextEdit:focus, QTableWidget:focus, QListWidget:focus {
    border: 1px solid #9db4c7;
}
QLineEdit:disabled, QComboBox:disabled { color: #59636b; background: #14181b; }
QComboBox QAbstractItemView {
    background: #14191d; color: #e7eaed; border: 1px solid #2a323a;
    selection-background-color: #34495c;
}
QComboBox::drop-down { border: none; width: 22px; }
QComboBox::down-arrow { image: none; border-left: 4px solid transparent; border-right: 4px solid transparent; border-top: 6px solid #9fb0be; width: 0; height: 0; margin-right: 8px; }

QTableWidget { gridline-color: #222a31; alternate-background-color: #12161a; }
QTableWidget::item { padding: 6px; }
QTableWidget::item:selected { background: #34495c; color: #ffffff; }
QTableWidget::item:disabled { color: #66717a; }
QHeaderView::section { background: #171d22; color: #aebac5; border: none; border-bottom: 1px solid #2a323a; padding: 7px; font-weight: 600; }
QTableCornerButton::section { background: #171d22; border: none; }

QScrollArea { border: none; background: transparent; }
QScrollBar:vertical { background: #0b0e11; width: 10px; margin: 0; }
QScrollBar::handle:vertical { background: #2f3b45; min-height: 30px; }
QScrollBar::handle:vertical:hover { background: #44576a; }
QScrollBar::add-line, QScrollBar::sub-line { height: 0; width: 0; }
QScrollBar::add-page, QScrollBar::sub-page { background: transparent; }
QScrollBar:horizontal { background: #0b0e11; height: 10px; }
QScrollBar::handle:horizontal { background: #2f3b45; min-width: 30px; }

QProgressBar { background: #0b0e11; border: 1px solid #2a323a; text-align: center; color: #dfe6eb; min-height: 20px; }
QProgressBar::chunk { background: #4a6d8c; }

QToolButton { background: transparent; border: 1px solid #2a323a; padding: 5px 10px; color: #b9c8d3; }
QToolButton:hover { background: #1c242a; border-color: #40505e; }
QToolButton:focus { border-color: #9db4c7; }
QToolButton:pressed { background: #26323b; }

QGroupBox { border: 1px solid #1b2127; margin-top: 12px; padding-top: 10px; }
QGroupBox::title { subcontrol-origin: margin; left: 10px; padding: 0 5px; color: #cbd4db; }

QCheckBox { spacing: 8px; }
QCheckBox::indicator { width: 15px; height: 15px; border: 1px solid #4a5763; background: #0b0e11; }
QCheckBox::indicator:hover { border-color: #7c9fbe; }
QCheckBox::indicator:checked { background: #4a6d8c; border-color: #9db4c7; }
QCheckBox::indicator:focus { border-color: #b7d0e5; }

QToolTip { background: #1c242a; color: #e7eaed; border: 1px solid #40505e; padding: 4px; }
)");
}
