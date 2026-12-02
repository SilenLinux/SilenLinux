pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ApplicationWindow {
    id: win
    required property var installer
    width: 1100
    height: 720
    minimumWidth: 520
    minimumHeight: 380
    title: "Silen Installer"
    color: "#141414"
    font.family: "Noto Sans"
    font.pixelSize: 14
    palette.windowText: ink
    palette.text: ink
    palette.buttonText: ink
    palette.base: surface
    palette.window: color
    palette.button: surface
    palette.highlight: accent
    palette.highlightedText: "#141414"
    palette.placeholderText: muted
    palette.disabled.windowText: muted
    palette.disabled.text: muted
    palette.disabled.buttonText: muted

    readonly property color ink: "#e8e8e8"
    readonly property color muted: "#999999"
    readonly property color accent: "#dddddd"
    readonly property color sidebar: "#101010"
    readonly property color surface: "#1c1c1c"
    readonly property color border: "#2c2c2c"
    readonly property color selected: "#252525"
    readonly property color good: "#adc7b9"
    readonly property color caution: "#e5bf8d"
    readonly property color danger: "#f2aaa9"
    readonly property int inset: width < 780 ? 20 : 36
    readonly property var steps: ["Welcome", "Localization", "Account", "Disk", "Summary", "Installation"]
    readonly property var locales: ["en_US.UTF-8", "de_DE.UTF-8", "fr_FR.UTF-8"]
    readonly property var keyboards: ["us", "de", "fr"]
    property int step: 0
    property bool busy: false
    property bool success: false
    property string serial: ""
    property string diskSequence: ""
    property string transcript: ""
    property string failureMessage: ""
    property string failedStage: ""
    property string timeZone: "UTC"
    property string timeZoneLabel: "Coordinated Universal Time (UTC)"
    property bool showPassword: false
    property bool logsExpanded: false
    property bool rebooting: false
    readonly property string logPath: "/var/log/silen-install.log"
    readonly property string errorText: installer.accountError(full.text, user.text, host.text,
                                                               password.text, again.text)
    readonly property string connectionStatus: installer.checking && !installer.online
                                                ? "Checking internet access…"
                                                : installer.connectivityMessage
    readonly property var selectedDisk: {
        return installer.disks.find(disk => disk.serial === serial && disk.diskseq === diskSequence &&
                                    disk.available && !disk.live) || ({})
    }
    readonly property var zoneMatches: {
        const query = zoneSearch.text.trim().toLowerCase()
        return installer.timeZones.filter(zone => zone.id.toLowerCase().includes(query) ||
                                                  zone.label.toLowerCase().includes(query))
    }
    readonly property bool canInstall: installer.online && !errorText && selectedDisk.available === true

    function navigate(page) {
        step = page
        if (page === 3)
            installer.scan()
    }
    function chooseTimeZone(id, label) {
        timeZone = id
        timeZoneLabel = label
        zoneDialog.close()
    }
    function requestInstall() {
        if (step === 4 && canInstall)
            confirmDialog.open()
    }
    function advance() {
        if (step === 4)
            requestInstall()
        else
            navigate(step + 1)
    }
    onStepChanged: (pageScroll.contentItem as Flickable).contentY = 0
    onActiveFocusItemChanged: {
        const item = activeFocusItem
        let ancestor = item
        while (ancestor && ancestor !== pages)
            ancestor = ancestor.parent
        if (!ancestor || !item)
            return
        const flickable = pageScroll.contentItem as Flickable
        const point = item.mapToItem(flickable.contentItem, 0, 0)
        if (point.y < flickable.contentY)
            flickable.contentY = Math.max(0, point.y - 8)
        else if (point.y + item.height > flickable.contentY + flickable.height)
            flickable.contentY = Math.min(flickable.contentHeight - flickable.height,
                                          point.y + item.height - flickable.height + 8)
    }
    onClosing: function(event) { event.accepted = !busy }

    Shortcut { sequence: "Alt+Right"; enabled: nextButton.visible && nextButton.enabled; onActivated: win.advance() }
    Shortcut { sequence: "Alt+Left"; enabled: win.step > 0 && win.step < 5; onActivated: win.navigate(win.step - 1) }
    Shortcut { sequence: "Alt+N"; enabled: win.step === 0; onActivated: win.installer.networkSetup() }
    Connections {
        target: win.installer
        function onMessage(line) {
            win.transcript = (win.transcript + line).slice(-60000)
            const prefix = "Installation stopped:"
            if (line.trim().startsWith(prefix))
                win.failureMessage = line.trim().slice(prefix.length).trim()
        }
        function onProgressChanged() {
            if (win.busy && win.installer.progressStage !== "Installation failed")
                win.failedStage = win.installer.progressStage
        }
        function onCompleted(ok) {
            win.busy = false
            win.success = ok
            win.logsExpanded = false
            win.step = 6
        }
        function onRebootFailed() {
            win.rebooting = false
            win.failureMessage = "Could not request a reboot. Restart from the power menu."
        }
    }

    component Copy: Label {
        Layout.fillWidth: true
        color: win.muted
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        lineHeight: 1.16
    }
    component Heading: Copy {
        color: win.ink
        font.pixelSize: 22
        font.weight: Font.DemiBold
        lineHeight: 1.05
    }
    component Caption: Copy {
        color: win.ink
        font.weight: Font.DemiBold
    }
    component Rule: Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: win.border
    }
    component Glyph: Canvas {
        id: glyph
        property string symbol: ""
        property color tint: win.accent
        implicitWidth: 18
        implicitHeight: 18
        onTintChanged: requestPaint()
        onSymbolChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.scale(width / 24, height / 24)
            ctx.strokeStyle = tint
            ctx.fillStyle = tint
            ctx.lineWidth = 1.65
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.beginPath()
            switch (symbol) {
            case "logo":
                ctx.moveTo(20, 6); ctx.lineTo(9, 6); ctx.lineTo(5, 10); ctx.lineTo(15, 14);
                ctx.lineTo(11, 18); ctx.lineTo(2, 18); ctx.stroke()
                ctx.beginPath(); ctx.arc(20, 6, 1.45, 0, Math.PI * 2); ctx.fill()
                break
            case "check":
                ctx.moveTo(5, 12); ctx.lineTo(10, 17); ctx.lineTo(19, 7); ctx.stroke()
                break
            case "down":
                ctx.moveTo(6, 9); ctx.lineTo(12, 15); ctx.lineTo(18, 9); ctx.stroke()
                break
            case "right":
                ctx.moveTo(6, 12); ctx.lineTo(18, 12); ctx.moveTo(13, 7); ctx.lineTo(18, 12);
                ctx.lineTo(13, 17); ctx.stroke()
                break
            case "warning":
                ctx.moveTo(12, 3); ctx.lineTo(22, 20); ctx.lineTo(2, 20); ctx.closePath(); ctx.stroke()
                ctx.beginPath(); ctx.moveTo(12, 9); ctx.lineTo(12, 13); ctx.stroke()
                ctx.beginPath(); ctx.arc(12, 16.4, 0.9, 0, Math.PI * 2); ctx.fill()
                break
            default:
                ctx.arc(12, 12, 3, 0, Math.PI * 2); ctx.fill()
            }
        }
    }
    component Action: Button {
        id: button
        property bool primary: false
        property bool destructive: false
        padding: 10
        leftPadding: 16
        rightPadding: 16
        implicitHeight: 38
        font.weight: Font.DemiBold
        contentItem: Label {
            text: button.text
            font: button.font
            color: button.enabled && button.primary ? "#141414" : button.enabled ? win.ink : win.muted
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 5
            color: {
                if (!button.enabled) return win.surface
                if (button.primary) {
                    if (button.destructive) return button.down ? "#b98282" : button.hovered ? "#dfb1b1" : win.danger
                    return button.down ? "#bdbdbd" : button.hovered ? "#eeeeee" : win.accent
                }
                return button.down || button.hovered ? win.selected : win.surface
            }
            border.width: button.visualFocus ? 2 : 1
            border.color: button.visualFocus ? (button.primary && button.enabled ? "#141414" : win.accent)
                                             : button.primary && button.enabled ? "transparent" : win.border
        }
    }
    component Field: TextField {
        id: field
        Layout.fillWidth: true
        implicitHeight: 39
        leftPadding: 11
        rightPadding: 11
        selectByMouse: true
        color: win.ink
        placeholderTextColor: win.muted
        selectionColor: win.accent
        selectedTextColor: "#141414"
        background: Rectangle {
            radius: 5
            color: win.surface
            border.width: field.activeFocus ? 2 : 1
            border.color: field.activeFocus ? win.accent : win.border
        }
    }
    component ListOption: ItemDelegate {
        id: option
        padding: 10
        leftPadding: 12
        rightPadding: 12
        contentItem: Copy {
            text: option.text
            color: win.ink
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
        }
        background: Rectangle {
            radius: 4
            color: option.highlighted || option.hovered || option.activeFocus ? win.selected : "transparent"
            border.width: option.visualFocus ? 1 : 0
            border.color: win.accent
        }
    }
    component Choice: ComboBox {
        id: box
        Layout.fillWidth: true
        implicitHeight: 39
        leftPadding: 11
        rightPadding: 36
        contentItem: Copy {
            text: box.displayText
            color: win.ink
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 5
            color: win.surface
            border.width: box.activeFocus ? 2 : 1
            border.color: box.activeFocus ? win.accent : win.border
        }
        indicator: Glyph {
            symbol: "down"
            x: box.width - width - 11
            y: (box.height - height) / 2
        }
        delegate: ListOption {
            required property int index
            required property var modelData
            width: box.width - 8
            text: box.textRole ? modelData[box.textRole] : modelData
            highlighted: box.highlightedIndex === index
        }
        popup: Popup {
            y: box.height + 4
            width: box.width
            padding: 4
            implicitHeight: contentItem.implicitHeight + 8
            contentItem: ListView {
                clip: true
                implicitHeight: contentHeight
                model: box.popup.visible ? box.delegateModel : null
                currentIndex: box.highlightedIndex
                ScrollBar.vertical: ScrollBar {}
            }
            background: Rectangle { radius: 5; color: win.surface; border.color: win.border }
        }
    }
    component FormLabel: Label {
        color: win.ink
        textFormat: Text.PlainText
        font.weight: Font.Medium
    }
    component PanelDialog: Dialog {
        id: panel
        modal: true
        parent: Overlay.overlay
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        padding: 22
        spacing: 12
        closePolicy: Popup.CloseOnEscape
        header: Label {
            text: panel.title
            color: win.ink
            font.pixelSize: 18
            font.weight: Font.DemiBold
            topPadding: 20
            leftPadding: 22
        }
        background: Rectangle { color: win.surface; radius: 8; border.color: win.border }
        Overlay.modal: Rectangle { color: "#a0000000" }
    }
    component LogView: ScrollView {
        Layout.fillWidth: true
        Layout.preferredHeight: 212
        visible: win.logsExpanded
        clip: true
        background: Rectangle { color: win.sidebar; border.color: win.border; radius: 5 }
        TextArea {
            text: win.logsExpanded ? win.transcript : ""
            textFormat: TextEdit.PlainText
            readOnly: true
            wrapMode: TextEdit.Wrap
            font.family: "monospace"
            font.pixelSize: 12
            color: win.ink
            padding: 10
            selectByMouse: true
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        Rectangle {
            color: win.sidebar
            Layout.preferredWidth: win.width < 780 ? 140 : 176
            Layout.fillHeight: true
            Rectangle { width: 1; height: parent.height; anchors.right: parent.right; color: win.border }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: win.width < 780 ? 10 : 14
                spacing: 3
                RowLayout {
                    Layout.leftMargin: 7
                    Layout.topMargin: 12
                    Layout.bottomMargin: 28
                    spacing: 8
                    Glyph { symbol: "logo"; Layout.preferredWidth: 25; Layout.preferredHeight: 25 }
                    Label { text: "Silen Linux"; color: win.ink; font.pixelSize: win.width < 780 ? 14 : 16; font.weight: Font.DemiBold }
                }
                Repeater {
                    model: win.steps
                    delegate: ItemDelegate {
                        id: nav
                        required property int index
                        required property string modelData
                        readonly property bool current: index === Math.min(win.step, 5)
                        readonly property bool finished: index < win.step && (index < 5 || win.success)
                        Layout.fillWidth: true
                        implicitHeight: 38
                        padding: 7
                        text: modelData
                        enabled: win.step < 5 && index < win.step
                        onClicked: win.navigate(index)
                        contentItem: RowLayout {
                            spacing: 7
                            Glyph { symbol: nav.finished ? "check" : "dot"; tint: nav.current ? win.ink : "#666666" }
                            Label { Layout.fillWidth: true; text: nav.text; color: nav.current ? win.ink : win.muted; font.weight: nav.current ? Font.DemiBold : Font.Normal }
                        }
                        background: Rectangle {
                            radius: 5
                            color: nav.enabled && nav.hovered ? win.surface : "transparent"
                            border.width: nav.visualFocus ? 1 : 0
                            border.color: win.accent
                            Rectangle {
                                visible: nav.current
                                anchors.verticalCenter: parent.verticalCenter
                                width: 2; height: 18; radius: 1; color: win.accent
                            }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                Rule { visible: win.height >= 440 }
                Copy {
                    visible: win.height >= 440
                    Layout.leftMargin: 7
                    Layout.topMargin: 9
                    Layout.bottomMargin: 4
                    text: "Version 1.0"
                    font.pixelSize: 12
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            ScrollView {
                id: pageScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                Item {
                    width: pageScroll.availableWidth
                    implicitHeight: pages.implicitHeight + 2 * win.inset
                    ColumnLayout {
                        id: pages
                        width: Math.min(720, parent.width - 2 * win.inset)
                        x: (parent.width - width) / 2
                        y: win.inset
                        spacing: 0

                        ColumnLayout {
                            visible: win.step === 0
                            Layout.fillWidth: true
                            spacing: 13
                            Image {
                                id: welcomeArt
                                objectName: "welcomeArt"
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(190, width * 0.3)
                                Layout.topMargin: 6
                                Layout.bottomMargin: 6
                                source: "qrc:/artwork/installer-pic.png"
                                fillMode: Image.PreserveAspectCrop
                                clip: true
                            }
                            Heading { text: "Install Silen Linux"; Layout.topMargin: 8 }
                            Copy { text: "Set up the InstantWM desktop. Installation requires internet access, 64-bit UEFI and a disk with at least 16 GiB." }
                            Rule { Layout.topMargin: 4; Layout.bottomMargin: 2 }
                            RowLayout {
                                spacing: 8
                                Glyph { symbol: win.installer.online ? "check" : "dot"; tint: win.installer.online ? win.good : win.caution }
                                Caption { text: win.connectionStatus; color: win.installer.online ? win.good : win.ink }
                            }
                            Copy { visible: text.length > 0; text: win.installer.checking ? "" : win.installer.connectivityDetail }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 8
                                Action { text: "Network setup"; onClicked: win.installer.networkSetup() }
                                Action { text: "Check again"; enabled: !win.installer.checking; onClicked: win.installer.refresh() }
                            }
                        }

                        ColumnLayout {
                            visible: win.step === 1
                            Layout.fillWidth: true
                            spacing: 13
                            Heading { text: "Language and region" }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.maximumWidth: 560
                                Layout.topMargin: 8
                                spacing: 7
                                FormLabel { text: "System language" }
                                Choice {
                                    id: languageBox
                                    objectName: "language"
                                    Accessible.name: "System language"
                                    model: win.installer.languages
                                    textRole: "label"
                                }
                                FormLabel { text: "Locale (regional formats)"; Layout.topMargin: 5 }
                                Choice {
                                    id: localeBox
                                    objectName: "locale"
                                    Accessible.name: "Locale (regional formats)"
                                    textRole: "label"
                                    model: [{label: "English (United States)", code: win.locales[0]},
                                            {label: "German (Germany)", code: win.locales[1]},
                                            {label: "French (France)", code: win.locales[2]}]
                                }
                                FormLabel { text: "Keyboard layout"; Layout.topMargin: 5 }
                                Choice {
                                    id: layoutBox
                                    objectName: "layout"
                                    Accessible.name: "Keyboard layout"
                                    model: ["English (US)", "German", "French"]
                                    onActivated: win.installer.setLayout(win.keyboards[currentIndex])
                                }
                                Field { placeholderText: "Type here to test the keyboard"; Accessible.name: placeholderText }
                                FormLabel { text: "Time zone"; Layout.topMargin: 5 }
                                Action {
                                    objectName: "zonePicker"
                                    Layout.fillWidth: true
                                    text: win.timeZoneLabel
                                    Accessible.name: "Time zone, " + text
                                    onClicked: zoneDialog.open()
                                }
                            }
                        }

                        ColumnLayout {
                            visible: win.step === 2
                            Layout.fillWidth: true
                            spacing: 12
                            Heading { text: "Account" }
                            Copy { text: "Use this account to sign in and administer your system." }
                            GridLayout {
                                Layout.fillWidth: true
                                Layout.maximumWidth: 660
                                Layout.topMargin: 9
                                columns: win.width < 780 ? 1 : 2
                                uniformCellWidths: true
                                columnSpacing: 18
                                rowSpacing: 12
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    FormLabel { text: "Full name" }
                                    Field { id: full; objectName: "full"; Accessible.name: "Full name" }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    FormLabel { text: "Username" }
                                    Field { id: user; objectName: "user"; Accessible.name: "Username"; inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    FormLabel { text: "Computer hostname" }
                                    Field { id: host; objectName: "host"; text: "silen"; Accessible.name: "Computer hostname"; inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText }
                                }
                            }
                            GridLayout {
                                Layout.fillWidth: true
                                Layout.maximumWidth: 660
                                columns: win.width < 780 ? 1 : 2
                                uniformCellWidths: true
                                rowSpacing: 12
                                columnSpacing: 18
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    FormLabel { text: "Password" }
                                    Field {
                                        id: password
                                        objectName: "password"
                                        Accessible.name: "Password"
                                        echoMode: win.showPassword ? TextInput.Normal : TextInput.Password
                                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                                        selectByMouse: win.showPassword
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    FormLabel { text: "Confirm password" }
                                    Field {
                                        id: again
                                        objectName: "again"
                                        Accessible.name: "Confirm password"
                                        echoMode: password.echoMode
                                        inputMethodHints: password.inputMethodHints
                                        selectByMouse: win.showPassword
                                    }
                                }
                            }
                            CheckBox {
                                id: visibilityToggle
                                text: "Show passwords"
                                checked: win.showPassword
                                onToggled: win.showPassword = checked
                                indicator: Rectangle {
                                    width: 18; height: 18; radius: 3
                                    x: visibilityToggle.leftPadding
                                    y: (visibilityToggle.height - height) / 2
                                    color: visibilityToggle.hovered || visibilityToggle.checked ? win.selected : win.surface
                                    border.width: visibilityToggle.visualFocus ? 2 : 1
                                    border.color: visibilityToggle.checked || visibilityToggle.visualFocus ? win.accent : win.muted
                                    Glyph { visible: visibilityToggle.checked; anchors.fill: parent; symbol: "check" }
                                }
                            }
                            Copy {
                                visible: text.length > 0 && (full.text.length > 0 || user.text.length > 0 || password.text.length > 0)
                                text: win.errorText
                                color: win.danger
                            }
                            Copy {
                                objectName: "passwordWarning"
                                visible: password.text.length > 0 && password.text.length < 12
                                text: "This password is short. Use a longer password for better protection."
                                color: win.caution
                            }
                        }

                        ColumnLayout {
                            visible: win.step === 3
                            Layout.fillWidth: true
                            spacing: 13
                            Heading { text: "Installation disk" }
                            Copy { text: "Choose the drive for Silen Linux. Mounted, removable and live installation drives are unavailable." }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 8
                                Caption { text: "Detected devices" }
                                Action { text: "Refresh devices"; onClicked: win.installer.scan() }
                            }
                            Rule {}
                            Copy { visible: win.installer.disks.length === 0; text: "No drives found. Check the connection and refresh devices."; color: win.caution }
                            ColumnLayout {
                                id: diskList
                                objectName: "diskList"
                                Layout.fillWidth: true
                                spacing: 0
                                Repeater {
                                    model: win.installer.disks
                                    delegate: RadioButton {
                                        id: diskChoice
                                        required property var modelData
                                        objectName: "diskChoice"
                                        Layout.fillWidth: true
                                        implicitHeight: Math.max(66, contentItem.implicitHeight + 20)
                                        padding: 10
                                        leftPadding: 36
                                        rightPadding: 12
                                        enabled: modelData.available === true && !modelData.live
                                        checked: enabled && win.serial === modelData.serial && win.diskSequence === modelData.diskseq
                                        text: [modelData.model || "Unknown model", modelData.path, modelData.capacity, modelData.reason].filter(Boolean).join(" · ")
                                        onClicked: {
                                            win.serial = modelData.serial
                                            win.diskSequence = modelData.diskseq
                                        }
                                        indicator: Rectangle {
                                            x: 12
                                            y: (diskChoice.height - height) / 2
                                            visible: diskChoice.enabled
                                            width: 15; height: 15; radius: 8
                                            color: "transparent"
                                            border.color: diskChoice.checked ? win.accent : win.muted
                                            Rectangle { visible: diskChoice.checked; anchors.centerIn: parent; width: 7; height: 7; radius: 4; color: win.accent }
                                        }
                                        contentItem: ColumnLayout {
                                            spacing: 3
                                            Caption { text: diskChoice.modelData.model || "Unknown model"; color: diskChoice.enabled ? win.ink : win.muted }
                                            Copy { text: [diskChoice.modelData.path, diskChoice.modelData.capacity].filter(Boolean).join("  ·  "); font.pixelSize: 13 }
                                            Copy {
                                                visible: !diskChoice.enabled
                                                text: diskChoice.modelData.live ? "Live installation medium" : (diskChoice.modelData.reason || "Unavailable")
                                                font.pixelSize: 12
                                                color: diskChoice.modelData.live ? win.caution : win.muted
                                            }
                                        }
                                        background: Rectangle {
                                            color: diskChoice.checked || (diskChoice.enabled && diskChoice.hovered) ? win.selected : "transparent"
                                            border.width: diskChoice.visualFocus ? 1 : 0
                                            border.color: win.accent
                                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: win.border }
                                        }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.topMargin: 5
                                spacing: 9
                                Glyph { symbol: "warning"; tint: win.caution; Layout.alignment: Qt.AlignTop }
                                Copy {
                                    text: win.selectedDisk.path ? "All data on " + win.selectedDisk.path + " will be erased after you confirm."
                                                                : "All data on the selected disk will be erased after you confirm."
                                    color: win.caution
                                }
                            }
                        }

                        ColumnLayout {
                            visible: win.step === 4
                            Layout.fillWidth: true
                            spacing: 14
                            Heading { text: "Review installation" }
                            Copy { text: "Check the settings before erasing the selected disk." }
                            Rule { Layout.topMargin: 7 }
                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 20
                                rowSpacing: 10
                                Copy { text: "Language" }
                                Caption { text: languageBox.currentText }
                                Copy { text: "Locale" }
                                Caption { text: win.locales[localeBox.currentIndex] || "" }
                                Copy { text: "Keyboard" }
                                Caption { text: layoutBox.currentText }
                                Copy { text: "Time zone" }
                                Caption { text: win.timeZoneLabel }
                                Copy { text: "Administrator"; Layout.minimumWidth: implicitWidth }
                                Caption { text: full.text + " (" + user.text + ")" }
                                Copy { text: "Hostname" }
                                Caption { text: host.text }
                                Copy { text: "Network" }
                                Caption { text: win.installer.online ? "Online · Fedora repository reachable" : win.connectionStatus; color: win.installer.online ? win.good : win.caution }
                                Copy { text: "Target disk" }
                                Caption { text: win.selectedDisk.available ? [win.selectedDisk.model || "Unknown model", win.selectedDisk.path, win.selectedDisk.capacity].join(" · ") : "Select an available disk" }
                            }
                            Rule {}
                            Copy { text: "You’ll be asked to confirm disk erasure and authenticate with the live environment password." }
                        }

                        ColumnLayout {
                            visible: win.step === 5
                            Layout.fillWidth: true
                            spacing: 15
                            Heading { text: "Installing Silen Linux" }
                            Copy { text: win.selectedDisk.path ? "Destination: " + win.selectedDisk.path : "Preparing the selected destination…" }
                            Rule { Layout.topMargin: 8 }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 10
                                spacing: 10
                                Caption {
                                    Layout.fillWidth: true
                                    text: win.installer.progressStage
                                    font.weight: Font.Medium
                                }
                                Label {
                                    objectName: "progressPercent"
                                    visible: win.installer.progressTotal > 0
                                    text: visible ? Math.floor(100 * win.installer.progressCompleted / win.installer.progressTotal) + "%" : ""
                                    color: win.ink
                                    font.features: { "tnum": 1 }
                                }
                            }
                            ProgressBar {
                                id: bar
                                objectName: "installProgress"
                                Layout.fillWidth: true
                                Layout.preferredHeight: 4
                                from: 0
                                to: Math.max(1, win.installer.progressTotal)
                                value: win.installer.progressCompleted
                                indeterminate: win.installer.progressTotal === 0
                                Accessible.name: win.installer.progressStage
                                background: Rectangle { radius: 2; color: win.border }
                                contentItem: Item {
                                    id: track
                                    clip: true
                                    Rectangle {
                                        visible: !bar.indeterminate
                                        width: bar.visualPosition * track.width
                                        height: track.height
                                        radius: 2
                                        color: win.accent
                                    }
                                    Rectangle {
                                        id: pulse
                                        visible: bar.indeterminate
                                        width: Math.min(115, track.width * 0.3)
                                        height: track.height
                                        radius: 2
                                        color: win.accent
                                        NumberAnimation on x {
                                            running: pulse.visible && win.busy && win.step === 5
                                            from: -pulse.width
                                            to: track.width
                                            duration: 1800
                                            loops: Animation.Infinite
                                        }
                                    }
                                }
                            }
                            Copy {
                                objectName: "packageCount"
                                visible: win.installer.progressTotal > 0
                                text: visible ? qsTr("%1 / %2 packages").arg(win.installer.progressCompleted).arg(win.installer.progressTotal) : ""
                                font.pixelSize: 12
                            }
                            Copy {
                                visible: text.length > 0
                                text: win.installer.progressDetail || (win.installer.progressStage === "Waiting for authorization"
                                                                         ? "Authenticate with the live environment password: silen" : "")
                            }
                            Action { text: win.logsExpanded ? "Hide installation log" : "Show installation log"; onClicked: win.logsExpanded = !win.logsExpanded }
                            LogView {}
                            Copy { visible: win.logsExpanded; text: win.logPath; font.family: "monospace"; font.pixelSize: 12 }
                        }

                        ColumnLayout {
                            visible: win.step === 6
                            Layout.fillWidth: true
                            spacing: 14
                            RowLayout {
                                spacing: 10
                                Glyph { symbol: win.success ? "check" : "warning"; tint: win.success ? win.good : win.danger; Layout.preferredWidth: 20; Layout.preferredHeight: 20 }
                                Heading { text: win.success ? "Installation complete" : "Installation failed" }
                            }
                            Copy {
                                text: win.success
                                      ? "Restart and remove the live medium when the machine restarts. If another system boots first, select Silen Linux or the installation drive from the firmware boot menu."
                                      : (win.failureMessage || "The installation stopped before the installed system could be verified.")
                                color: win.success ? win.muted : win.danger
                            }
                            Copy { visible: !win.success && win.failedStage.length > 0; text: "Last stage: " + win.failedStage }
                            Copy { visible: win.success && win.failureMessage.length > 0; text: win.failureMessage; color: win.danger }
                            Rule { Layout.topMargin: 8 }
                            Action { text: win.logsExpanded ? "Hide diagnostic log" : "Show diagnostic log"; onClicked: win.logsExpanded = !win.logsExpanded }
                            LogView {}
                            Copy { text: "Installation log"; visible: win.logsExpanded }
                            Copy { text: win.logPath; visible: win.logsExpanded; font.family: "monospace"; font.pixelSize: 12 }
                            Copy { text: "/var/log/silen-install/"; visible: win.logsExpanded; font.family: "monospace"; font.pixelSize: 12 }
                        }
                    }
                }
            }
            Rule { visible: win.step !== 5 }
            RowLayout {
                visible: win.step !== 5
                Layout.fillWidth: true
                Layout.leftMargin: win.inset
                Layout.rightMargin: win.inset
                Layout.topMargin: 13
                Layout.bottomMargin: 13
                spacing: 8
                Action { text: "Back"; visible: win.step > 0 && win.step < 5; onClicked: win.navigate(win.step - 1) }
                Item { Layout.fillWidth: true }
                Action {
                    id: nextButton
                    objectName: "nextButton"
                    text: win.step === 4 ? "Review and install" : "Continue"
                    visible: win.step < 5
                    primary: true
                    enabled: win.step === 0 ? win.installer.online
                           : win.step === 2 ? !win.errorText
                           : win.step === 3 ? win.selectedDisk.available === true
                           : win.step === 4 ? win.canInstall : true
                    onClicked: win.advance()
                }
                Action {
                    objectName: "rebootLater"
                    text: "Reboot later"
                    visible: win.step === 6 && win.success
                    enabled: !win.rebooting
                    onClicked: win.close()
                }
                Action {
                    objectName: "rebootNow"
                    text: win.rebooting ? "Rebooting…" : "Reboot now"
                    visible: win.step === 6 && win.success
                    enabled: !win.rebooting
                    primary: true
                    onClicked: { win.rebooting = true; win.installer.reboot() }
                }
                Action { objectName: "closeButton"; text: "Close"; primary: true; visible: win.step === 6 && !win.success; onClicked: win.close() }
            }
        }
    }

    PanelDialog {
        id: zoneDialog
        objectName: "zoneDialog"
        title: "Select time zone"
        width: Math.min(570, win.width - 32)
        height: Math.min(500, win.height - 32)
        contentItem: ColumnLayout {
            spacing: 9
            Field {
                id: zoneSearch
                objectName: "zoneSearch"
                placeholderText: "Search by city, country or zone ID"
                Accessible.name: placeholderText
                onAccepted: {
                    if (win.zoneMatches.length > 0)
                        win.chooseTimeZone(win.zoneMatches[0].id, win.zoneMatches[0].label)
                }
                Keys.onDownPressed: {
                    if (zoneList.count > 0) {
                        zoneList.currentIndex = 0
                        zoneList.forceActiveFocus()
                    }
                }
            }
            Copy { visible: zoneList.count === 0; text: "No matching time zones." }
            ListView {
                id: zoneList
                objectName: "zoneList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: win.zoneMatches
                ScrollBar.vertical: ScrollBar {}
                Keys.onReturnPressed: {
                    const zone = win.zoneMatches[currentIndex]
                    if (zone) win.chooseTimeZone(zone.id, zone.label)
                }
                delegate: ListOption {
                    required property var modelData
                    required property int index
                    width: zoneList.width - 12
                    text: modelData.label + "   ·   " + modelData.id
                    highlighted: zoneList.activeFocus ? zoneList.currentIndex === index : modelData.id === win.timeZone
                    onClicked: win.chooseTimeZone(modelData.id, modelData.label)
                }
            }
        }
        onOpened: {
            zoneSearch.clear()
            zoneSearch.forceActiveFocus()
            const index = win.zoneMatches.findIndex(zone => zone.id === win.timeZone)
            if (index >= 0) zoneList.positionViewAtIndex(index, ListView.Center)
        }
    }

    PanelDialog {
        id: confirmDialog
        objectName: "confirmDialog"
        title: "Confirm disk erasure"
        width: Math.min(510, win.width - 32)
        contentItem: ColumnLayout {
            spacing: 12
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 20
                rowSpacing: 7
                Copy { text: "Device" }
                Caption { objectName: "dialogPath"; text: win.selectedDisk.path || "Unknown" }
                Copy { text: "Model" }
                Caption { objectName: "dialogModel"; text: win.selectedDisk.model || "Unknown model" }
                Copy { text: "Capacity" }
                Caption { objectName: "dialogCapacity"; text: win.selectedDisk.capacity || "Unknown" }
            }
            Rule {}
            Caption {
                objectName: "dialogWarning"
                text: "All existing data on " + (win.selectedDisk.path || "the selected disk") + " will be permanently erased. This cannot be undone."
                color: win.danger
            }
            Copy { text: "Use the live environment password (silen) at the authorization prompt." }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8
                Item { Layout.fillWidth: true }
                Action { id: cancelButton; objectName: "cancelButton"; text: "Cancel"; focus: true; onClicked: confirmDialog.reject() }
                Action { objectName: "installButton"; text: "Install Silen Linux"; primary: true; destructive: true; enabled: win.canInstall; onClicked: confirmDialog.accept() }
            }
        }
        onOpened: cancelButton.forceActiveFocus()
        onAccepted: {
            if (!win.canInstall)
                return
            win.failureMessage = ""
            win.failedStage = ""
            win.transcript = ""
            win.logsExpanded = false
            win.busy = true
            win.step = 5
            win.installer.install({full: full.text, user: user.text, host: host.text, password: password.text,
                                   language: win.installer.languages[languageBox.currentIndex].code,
                                   lang: win.locales[localeBox.currentIndex], layout: win.keyboards[layoutBox.currentIndex],
                                   zone: win.timeZone, serial: win.serial, disk: win.selectedDisk.name, diskseq: win.diskSequence})
            win.showPassword = false
            password.clear()
            again.clear()
        }
    }
}
