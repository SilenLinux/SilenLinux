import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
ApplicationWindow {
    id: win
    visible: true; width: 950; height: 640; minimumWidth: 720; minimumHeight: 480
    title: "Silen Installer"; color: "#101722"; font.family: "Noto Sans"; font.pixelSize: 15
    palette.windowText: "#e8eef4"; palette.text: "#e8eef4"; palette.buttonText: "#e8eef4"
    palette.base: "#192535"; palette.button: "#31475d"; palette.highlight: "#6f9fc4"; palette.window: color
    palette.placeholderText: "#aebdca"; palette.highlightedText: "#ffffff"
    palette.light: "#2a4054"; palette.mid: "#24384a"; palette.midlight: "#203244"; palette.dark: "#1b2b3b"
    palette.brightText: "#ffffff"
    palette.disabled.windowText: "#91a3b3"; palette.disabled.text: "#91a3b3"; palette.disabled.buttonText: "#91a3b3"
    palette.disabled.base: "#141f2c"; palette.disabled.button: "#253646"; palette.disabled.highlight: "#3a5266"
    readonly property color textColor: "#e8eef4"
    readonly property color mutedColor: "#aebdca"
    readonly property color disabledText: "#91a3b3"
    readonly property color errorColor: "#ffb4b4"
    readonly property color warningColor: "#f3cf7a"
    readonly property color fieldColor: "#192535"
    readonly property color selectedColor: "#20384d"
    readonly property color accentColor: "#6f9fc4"
    readonly property color borderColor: "#3a5266"
    property int step: 0
    property bool busy: false
    property bool success: false
    property string serial: ""
    property string transcript: ""
    property string failureMessage: ""
    property string timeZone: "UTC"
    property string timeZoneLabel: "UTC — Coordinated Universal Time"
    property string zoneQuery: ""
    property bool rebooting: false
    readonly property string logPath: "/var/log/silen-install.log"
    readonly property var selectedDisk: {
        var list = installer.disks
        for (var i = 0; i < list.length; ++i)
            if (list[i].serial === win.serial) return list[i]
        return ({})
    }
    readonly property var steps: ["Welcome","Internet connection","Localization","User account","Installation destination","Installation summary","Installation progress","Completion"]
    readonly property string errorText: installer.accountError(full.text,user.text,host.text,password.text,again.text)
    readonly property var zoneMatches: {
        var query = win.zoneQuery.toLowerCase()
        var source = installer.timeZones
        var result = []
        for (var i = 0; i < source.length; ++i) {
            var item = source[i]
            if (query === "" || item.id.toLowerCase().indexOf(query) >= 0 || item.label.toLowerCase().indexOf(query) >= 0)
                result.push(item)
        }
        return result
    }
    function languageAt(index) {
        var list = installer.languages
        if (index >= 0 && index < list.length) return list[index]
        return {code: "en", label: "English", locale: "en_US.UTF-8", layout: "us"}
    }
    function syncLanguage() {
        var item = languageAt(languageBox.currentIndex)
        var localeIndex = localeBox.find(item.locale)
        if (localeIndex >= 0) localeBox.currentIndex = localeIndex
        var layoutIndex = layoutBox.find(item.layout)
        if (layoutIndex >= 0) {
            layoutBox.currentIndex = layoutIndex
            installer.setLayout(item.layout)
        }
    }
    function chooseTimeZone(id, label) {
        win.timeZone = id
        win.timeZoneLabel = label
        zoneDialog.close()
    }
    function requestInstall() {
        if (win.step === 5 && installer.online && win.serial !== "" && win.selectedDisk.available === true)
            confirmDialog.open()
    }
    onClosing: function(close) { if (busy) close.accepted=false }
    component Note: Label { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: win.mutedColor; lineHeight: 1.18 }
    component Field: TextField {
        id: field; Layout.fillWidth: true; selectByMouse: true
        color: field.enabled ? win.textColor : win.disabledText
        placeholderTextColor: win.mutedColor
        palette.text: color; palette.placeholderText: win.mutedColor; palette.base: win.fieldColor
        palette.highlight: win.accentColor; palette.highlightedText: "#ffffff"
        background: Rectangle {
            color: field.palette.base; radius: 4; border.width: 1
            border.color: field.activeFocus ? win.accentColor : win.borderColor
        }
    }
    component ActionButton: Button {
        palette.buttonText: enabled ? win.textColor : win.disabledText
        palette.button: enabled ? "#31475d" : "#253646"
        palette.dark: "#24384a"; palette.light: "#4a6680"
    }
    component Choice: ComboBox {
        Layout.fillWidth: true
        palette.window: win.fieldColor; palette.windowText: win.textColor
        palette.text: win.textColor; palette.buttonText: win.textColor
        palette.base: win.fieldColor; palette.highlight: win.accentColor
        palette.highlightedText: "#ffffff"; palette.placeholderText: win.mutedColor
    }
    Shortcut { sequence: "Alt+Right"; enabled: nextButton.visible && nextButton.enabled && win.step < 5; onActivated: nextButton.clicked() }
    Shortcut { sequence: "Alt+Left"; enabled: win.step > 0 && win.step < 6; onActivated: win.step-- }
    Shortcut { sequence: "Alt+N"; enabled: win.step === 1; onActivated: installer.networkSetup() }
    Connections {
        target: installer
        function onMessage(line) {
            win.transcript=(win.transcript+line).slice(-30000)
            var parts=line.trim().split("\n")
            for (var i=0; i<parts.length; ++i) {
                var text=parts[i].trim()
                if (text.indexOf("Installation stopped:") === 0)
                    win.failureMessage=text.substring("Installation stopped:".length).trim()
            }
        }
        function onCompleted(ok) {
            win.busy=false; win.success=ok; win.step=7
            if (!ok && win.failureMessage === "") {
                var lines=win.transcript.trim().split("\n")
                var last=lines.length > 0 ? lines[lines.length-1].trim() : ""
                if (last !== "")
                    win.failureMessage=last
            }
        }
    }
    RowLayout {
        anchors.fill: parent; spacing: 0
        Rectangle {
            color: "#0b1018"; Layout.preferredWidth: 205; Layout.fillHeight: true
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 22; spacing: 12
                Label { text: "Silen Linux"; font.pixelSize: 25; font.weight: Font.DemiBold }
                Rectangle { Layout.fillWidth: true; height: 1; color: "#3a4c5e" }
                Repeater {
                    model: win.steps
                    Label { required property int index; required property string modelData
                        text: modelData; color: index===win.step ? "#cfe6f7" : win.mutedColor
                        font.weight: index===win.step ? Font.Bold : Font.Normal; font.pixelSize: 14 }
                }
                Item { Layout.fillHeight: true }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: livePassword.implicitHeight + 20
                    radius: 4; color: "#2a2618"; border.width: 1; border.color: win.warningColor
                    ColumnLayout {
                        id: livePassword
                        anchors.fill: parent; anchors.margins: 10; spacing: 4
                        Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
                            text: "Live environment root password: silen"
                            color: win.warningColor; font.weight: Font.Bold; font.pixelSize: 13 }
                        Label { Layout.fillWidth: true; wrapMode: Text.WordWrap
                            text: "Use this password for the installer authorization prompt. It is live-only and is not set on the installed system."
                            color: win.mutedColor; font.pixelSize: 12 }
                    }
                }
                Label { text: "Silen Linux 1.0 · x86_64"; font.pixelSize: 12; color: win.mutedColor }
            }
        }
        ColumnLayout {
            Layout.margins: 30; Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16
            Label { text: win.steps[win.step]; font.pixelSize: 28; font.weight: Font.DemiBold }
            StackLayout {
                currentIndex: win.step; Layout.fillWidth: true; Layout.fillHeight: true
                ColumnLayout {
                    Image { source: splashArtwork; Layout.fillWidth: true; Layout.fillHeight: true; fillMode: Image.PreserveAspectFit }
                    Note { text: "Welcome to Silen Linux. Install a lightweight Silen system with the InstantWM Wayland desktop on a standard SATA or NVMe disk. The installation uses the Fedora 45 package base and requires an internet connection." }
                }
                ColumnLayout {
                    Note { text: installer.checking && !installer.online ? "Checking Silen Linux installation repositories…" : installer.connectivityMessage }
                    Note { visible: installer.connectivityDetail.length > 0 && !installer.checking; text: installer.connectivityDetail; color: installer.online ? win.mutedColor : win.errorColor }
                    Note { visible: installer.checking && installer.online; text: "Rechecking connectivity…"; color: win.mutedColor }
                    RowLayout { ActionButton { text: "Open Network Setup"; onClicked: installer.networkSetup() } ActionButton { text: installer.checking ? "Checking…" : "Refresh"; enabled: !installer.checking; onClicked: installer.refresh() } }
                    Note { text: "Wi-Fi and Ethernet connections are detected automatically. Network Setup opens nmtui."; color: win.mutedColor }
                    Item { Layout.fillHeight: true }
                    Timer { interval: 10000; running: win.step===1; repeat: true; onTriggered: installer.refresh() }
                }
                ColumnLayout {
                    Label { text: "System language" }
                    Choice { id: languageBox; objectName: "language"; model: installer.languages; textRole: "label"; onActivated: win.syncLanguage() }
                    Label { text: "Locale (regional formats)" }
                    Choice { id: localeBox; objectName: "locale"; model: ["en_US.UTF-8","de_DE.UTF-8","fr_FR.UTF-8"] }
                    Label { text: "Keyboard layout" }
                    Choice { id: layoutBox; objectName: "layout"; onActivated: installer.setLayout(currentText); model: ["us","de","fr"] }
                    Field { placeholderText: "Test the selected keyboard layout" }
                    Label { text: "Time zone" }
                    Field {
                        id: zoneField; objectName: "zone"; readOnly: true; text: win.timeZoneLabel
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: zoneDialog.open() }
                    }
                    RowLayout {
                        Note { text: "Search by region, city or IANA name."; Layout.fillWidth: true }
                        ActionButton { objectName: "zonePicker"; text: "Search time zones"; onClicked: zoneDialog.open() }
                    }
                    Item { Layout.fillHeight: true }
                }
                ColumnLayout {
                    Field { id: full; objectName: "full"; placeholderText: "Full name" }
                    Field { id: user; objectName: "user"; placeholderText: "Username" }
                    Field { id: host; objectName: "host"; placeholderText: "Computer hostname"; text: "silen" }
                    Field { id: password; objectName: "password"; placeholderText: "Password"; echoMode: TextInput.Password }
                    Field { id: again; objectName: "again"; placeholderText: "Confirm password"; echoMode: TextInput.Password }
                    Note { text: win.errorText; color: win.errorColor }
                    Note { objectName: "passwordWarning"; visible: password.text.length > 0 && password.text.length < 12; text: "Short passwords are allowed, but a longer password is safer."; color: win.warningColor }
                    Item { Layout.fillHeight: true }
                }
                ColumnLayout {
                    Note { text: "Select a standard SATA or NVMe disk. Existing partitions on the selected disk will be erased after you confirm the installation. The live medium is excluded." }
                    Note { visible: installer.disks.length === 0; text: "No disks found. Check the connection and refresh devices."; color: win.warningColor }
                    ListView {
                        id: diskList; objectName: "diskList"; Layout.fillWidth: true; Layout.fillHeight: true; clip: true; model: installer.disks
                        delegate: RadioButton {
                            id: diskChoice; objectName: "diskChoice"; required property var modelData
                            width: ListView.view.width; padding: 10; spacing: 10
                            text: modelData.available ? modelData.label : modelData.label + "  —  " + modelData.reason
                            enabled: modelData.available
                            checked: win.serial!=="" && win.serial===modelData.serial
                            palette.windowText: enabled ? win.textColor : win.disabledText
                            palette.text: palette.windowText
                            palette.buttonText: palette.windowText
                            palette.highlight: win.accentColor
                            palette.highlightedText: "#ffffff"
                            background: Rectangle {
                                radius: 4; border.width: 1
                                color: diskChoice.checked ? win.selectedColor : diskChoice.hovered && diskChoice.enabled ? "#162433" : "transparent"
                                border.color: diskChoice.checked ? win.accentColor : win.borderColor
                            }
                            onClicked: { win.serial=modelData.serial }
                        }
                    }
                    ActionButton { text: "Refresh devices"; onClicked: { win.serial=""; installer.scan() } }
                }
                ColumnLayout {
                    Note { text: (win.selectedDisk.label || "No disk selected")+"\n"+full.text+" ("+user.text+") @ "+host.text+"\n"+win.languageAt(languageBox.currentIndex).label+"  ·  "+localeBox.currentText+"  ·  "+layoutBox.currentText+"  ·  "+win.timeZone+"\nInstantWM Wayland · Silen online installation" }
                    Note { text: "Anaconda will partition and format the selected disk. A confirmation dialog will appear before any changes are made." }
                    Note { text: "Live environment root password: silen"; color: win.warningColor; font.weight: Font.Bold }
                    Item { Layout.fillHeight: true }
                }
                ColumnLayout {
                    ProgressBar {
                        objectName: "installProgress"; Layout.fillWidth: true; from: 0; to: 100
                        value: installer.progressPercent
                        palette.highlight: win.accentColor; palette.base: win.fieldColor
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label { Layout.fillWidth: true; text: installer.progressStage; color: win.textColor; font.weight: Font.DemiBold }
                        Label { text: Math.round(installer.progressPercent) + "%"; color: win.mutedColor }
                    }
                    Note { visible: installer.progressDetail.length > 0; text: installer.progressDetail }
                    Note { visible: !win.busy; text: win.success ? "The installed system is ready." : "The installer is no longer running. Review the log before retrying."; color: win.mutedColor }
                    CheckBox { id: logs; text: "Show installation log"; palette.text: win.textColor; palette.windowText: win.textColor }
                    ScrollView { Layout.fillWidth: true; Layout.fillHeight: true; visible: logs.checked
                        TextArea { text: win.transcript; readOnly: true; wrapMode: TextEdit.Wrap; font.family: "monospace"; color: win.textColor; palette.text: win.textColor; palette.base: win.fieldColor; palette.highlight: win.accentColor; palette.highlightedText: "#ffffff"; selectByMouse: true } }
                }
                ColumnLayout {
                    Label { text: win.success ? "Installation complete" : "Installation failed"; font.pixelSize: 22; font.weight: Font.DemiBold; color: win.success ? win.textColor : win.errorColor }
                    Note { text: win.success ? "Silen Linux was installed successfully. Remove the live USB, then choose Reboot now or Reboot later." : "Installation failed: " + (win.failureMessage || "No details were reported. Inspect the installation log before retrying."); color: win.success ? win.mutedColor : win.errorColor }
                    Note { visible: win.success && win.failureMessage.length > 0; text: win.failureMessage; color: win.errorColor }
                    RowLayout {
                        visible: win.success; spacing: 10
                        ActionButton { objectName: "rebootNow"; text: win.rebooting ? "Rebooting…" : "Reboot now"; enabled: !win.rebooting; onClicked: { if (installer.reboot()) win.rebooting=true; else win.failureMessage="Could not request a reboot. Restart from the power menu." } }
                        ActionButton { objectName: "rebootLater"; text: "Reboot later"; enabled: !win.rebooting; onClicked: win.close() }
                    }
                    ActionButton { visible: !win.success; objectName: "closeButton"; text: "Close"; onClicked: win.close() }
                    Note { text: "Full installation log: " + win.logPath; color: win.mutedColor }
                    ScrollView { Layout.fillWidth: true; Layout.fillHeight: true; visible: !win.success
                        TextArea { text: win.transcript; readOnly: true; wrapMode: TextEdit.Wrap; color: win.textColor; palette.text: win.textColor; palette.base: win.fieldColor; palette.highlight: win.accentColor; palette.highlightedText: "#ffffff"; selectByMouse: true } }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                ActionButton { text: "Back"; visible: win.step>0 && win.step<6; onClicked: win.step-- }
                Item { Layout.fillWidth: true }
                ActionButton {
                    id: nextButton; objectName: "nextButton"; visible: win.step!==6 && win.step!==7; text: win.step===5 ? "Review and install" : "Continue"
                    enabled: win.step===1 ? installer.online : win.step===3 ? !win.errorText : win.step===4 ? win.selectedDisk.available === true : win.step===5 ? installer.online && win.selectedDisk.available === true : true
                    onClicked: {
                        if (win.step===7) { win.close(); return }
                        if (win.step===5) { win.requestInstall(); return }
                        if (win.step===3) { win.serial=""; installer.scan() }
                        win.step++
                    }
                }
            }
        }
    }
    Dialog {
        id: zoneDialog; objectName: "zoneDialog"
        title: "Select time zone"
        modal: true; parent: Overlay.overlay
        x: (parent.width - width) / 2; y: (parent.height - height) / 2
        width: 640; height: 520; padding: 20; spacing: 12
        closePolicy: Popup.CloseOnEscape
        palette.window: win.fieldColor; palette.windowText: win.textColor
        background: Rectangle { color: win.fieldColor; border.color: win.borderColor; radius: 6 }
        contentItem: ColumnLayout {
            spacing: 10
            Field { id: zoneSearch; objectName: "zoneSearch"; placeholderText: "Search region, city or time zone"; Layout.fillWidth: true; onTextChanged: { if (text !== win.zoneQuery) win.zoneQuery=text } onAccepted: { if (win.zoneMatches.length > 0) win.chooseTimeZone(win.zoneMatches[0].id, win.zoneMatches[0].label) } }
            ListView {
                id: zoneList; objectName: "zoneList"; Layout.fillWidth: true; Layout.fillHeight: true; clip: true; model: win.zoneMatches
                delegate: ItemDelegate {
                    required property var modelData
                    width: ListView.view.width; text: modelData.label
                    palette.text: win.textColor; palette.highlightedText: "#ffffff"; palette.highlight: win.accentColor
                    onClicked: win.chooseTimeZone(modelData.id, modelData.label)
                }
            }
        }
        onOpened: { win.zoneQuery=""; zoneSearch.text=""; zoneSearch.forceActiveFocus(); for (var i=0; i<win.zoneMatches.length; ++i) if (win.zoneMatches[i].id === win.timeZone) zoneList.positionViewAtIndex(i, ListView.Center) }
    }
    Dialog {
        id: confirmDialog; objectName: "confirmDialog"
        title: "Confirm installation"
        modal: true; parent: Overlay.overlay
        x: (parent.width - width) / 2; y: (parent.height - height) / 2
        width: 560; padding: 24; spacing: 16
        closePolicy: Popup.CloseOnEscape
        palette.window: win.fieldColor; palette.windowText: win.textColor
        background: Rectangle { color: win.fieldColor; border.color: win.borderColor; radius: 6 }
        contentItem: ColumnLayout {
            spacing: 12
            Label { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Review the selected disk before installation."; color: win.mutedColor }
            GridLayout {
                Layout.fillWidth: true; columns: 2; columnSpacing: 16; rowSpacing: 6
                Label { text: "Device"; color: win.mutedColor }
                Label { objectName: "dialogPath"; text: win.selectedDisk.path || "Unknown"; color: win.textColor; font.weight: Font.DemiBold }
                Label { text: "Model"; color: win.mutedColor }
                Label { objectName: "dialogModel"; text: win.selectedDisk.model || "Unknown model"; color: win.textColor; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true }
                Label { text: "Capacity"; color: win.mutedColor }
                Label { objectName: "dialogCapacity"; text: win.selectedDisk.capacity || "Unknown"; color: win.textColor }
            }
            Label {
                objectName: "dialogWarning"; Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: "All existing data on " + (win.selectedDisk.path || "the selected disk") + " will be permanently erased. This cannot be undone."
                color: win.errorColor; font.weight: Font.DemiBold
            }
        }
        footer: RowLayout {
            width: confirmDialog.availableWidth; spacing: 8
            Item { Layout.fillWidth: true }
            ActionButton { id: cancelButton; objectName: "cancelButton"; text: "Cancel"; focus: true; onClicked: confirmDialog.reject() }
            ActionButton { objectName: "installButton"; text: "Install Silen Linux"; enabled: installer.online && win.serial !== "" && win.selectedDisk.available === true; onClicked: confirmDialog.accept() }
        }
        onOpened: cancelButton.forceActiveFocus()
        onAccepted: {
            if (!installer.online || !win.selectedDisk.available || win.serial === "")
                return
            win.busy=true; win.step=6; win.failureMessage=""
            var language = win.languageAt(languageBox.currentIndex)
            installer.install({full:full.text,user:user.text,host:host.text,password:password.text,language:language.code,lang:localeBox.currentText,layout:layoutBox.currentText,zone:win.timeZone,serial:win.serial})
            password.clear(); again.clear()
        }
    }
}
