import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
ApplicationWindow {
    id: win
    visible: true; width: 950; height: 640; minimumWidth: 720; minimumHeight: 480
    title: "Silen Installer"; color: "#101722"; font.family: "Noto Sans"; font.pixelSize: 15
    palette.windowText: "#e4e9ef"; palette.text: "#e4e9ef"; palette.buttonText: "#e4e9ef"
    palette.base: "#192535"; palette.button: "#31475d"; palette.highlight: "#496b89"; palette.window: color
    property int step: 0
    property bool busy: false
    property bool success: false
    property string serial: ""
    property string diskLabel: ""
    property string transcript: ""
    readonly property var steps: ["Welcome","Internet connection","Localization","User account","Installation destination","Installation summary","Installation progress","Completion"]
    readonly property string errorText: installer.accountError(full.text,user.text,host.text,password.text,again.text)
    onClosing: function(close) { if (busy) close.accepted=false }
    component Note: Label { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: "#b8c6d4"; lineHeight: 1.18 }
    component Field: TextField { Layout.fillWidth: true; selectByMouse: true }
    Shortcut { sequence: "Alt+Right"; enabled: nextButton.visible && nextButton.enabled && win.step < 5; onActivated: nextButton.clicked() }
    Shortcut { sequence: "Alt+Left"; enabled: win.step > 0 && win.step < 6; onActivated: win.step-- }
    Shortcut { sequence: "Alt+N"; enabled: win.step === 1; onActivated: installer.networkSetup() }
    Connections {
        target: installer
        function onMessage(line) { win.transcript=(win.transcript+line).slice(-30000) }
        function onCompleted(ok) { win.busy=false; win.success=ok; win.step=7 }
    }
    RowLayout {
        anchors.fill: parent; spacing: 0
        Rectangle {
            color: "#0b1018"; Layout.preferredWidth: 205; Layout.fillHeight: true
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 22; spacing: 12
                Label { text: "Silen Linux"; font.pixelSize: 25; font.weight: Font.DemiBold }
                Rectangle { Layout.fillWidth: true; height: 1; color: "#344455" }
                Repeater {
                    model: win.steps
                    Label { required property int index; required property string modelData
                        text: modelData; color: index===win.step ? "#b0d2ed" : "#8294a5"
                        font.weight: index===win.step ? Font.Bold : Font.Normal; font.pixelSize: 14 }
                }
                Item { Layout.fillHeight: true }
                Label { text: "Silen Linux 1.0 · x86_64"; font.pixelSize: 12; color: "#899cab" }
            }
        }
        ColumnLayout {
            Layout.margins: 30; Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16
            Label { text: win.steps[win.step]; font.pixelSize: 28; font.weight: Font.DemiBold }
            StackLayout {
                currentIndex: win.step; Layout.fillWidth: true; Layout.fillHeight: true
                ColumnLayout {
                    Image { source: splashArtwork; Layout.fillWidth: true; Layout.fillHeight: true; fillMode: Image.PreserveAspectFit }
                    Note { text: "Welcome to Silen Linux. Install a lightweight Silen system with the InstantWM Wayland desktop on a dedicated empty disk. The installation uses the Fedora 45 package base and requires an internet connection." }
                }
                ColumnLayout {
                    Note { text: installer.checking && !installer.online ? "Checking Silen Linux installation repositories…" : installer.connectivityMessage }
                    Note { visible: installer.connectivityDetail.length > 0 && !installer.checking; text: installer.connectivityDetail }
                    Note { visible: installer.checking && installer.online; text: "Rechecking connectivity…"; color: "#8294a5" }
                    RowLayout { Button { text: "Open Network Setup"; onClicked: installer.networkSetup() } Button { text: installer.checking ? "Checking…" : "Refresh"; enabled: !installer.checking; onClicked: installer.refresh() } }
                    Note { text: "Wi-Fi and Ethernet connections are detected automatically. Network Setup opens nmtui."; color: "#8294a5" }
                    Item { Layout.fillHeight: true }
                    Timer { interval: 10000; running: win.step===1; repeat: true; onTriggered: installer.refresh() }
                }
                ColumnLayout {
                    Label { text: "System language" }
                    ComboBox { id: lang; objectName: "lang"; model: ["en_US.UTF-8","de_DE.UTF-8","fr_FR.UTF-8"] }
                    Label { text: "Keyboard layout" }
                    ComboBox { id: layoutBox; onActivated: installer.setLayout(currentText); model: ["us","de","fr"] }
                    Field { placeholderText: "Test the selected keyboard layout" }
                    Label { text: "Time zone" }
                    ComboBox { id: zone; objectName: "zone"; model: installer.zones; Component.onCompleted: currentIndex=find("UTC"); Layout.fillWidth: true }
                    Item { Layout.fillHeight: true }
                }
                ColumnLayout {
                    Field { id: full; objectName: "full"; placeholderText: "Full name" }
                    Field { id: user; objectName: "user"; placeholderText: "Username" }
                    Field { id: host; objectName: "host"; placeholderText: "Computer hostname"; text: "silen" }
                    Field { id: password; objectName: "password"; placeholderText: "Password"; echoMode: TextInput.Password }
                    Field { id: again; objectName: "again"; placeholderText: "Confirm password"; echoMode: TextInput.Password }
                    Note { text: win.errorText }
                    Item { Layout.fillHeight: true }
                }
                ColumnLayout {
                    Note { text: "Select a dedicated empty disk. Installation creates an EFI partition, a boot partition and a root filesystem." }
                    ListView {
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; model: installer.disks
                        delegate: RadioButton { required property var modelData; width: ListView.view.width; text: modelData.label; enabled: modelData.available; checked: win.serial!=="" && win.serial===modelData.serial
                            onClicked: { win.serial=modelData.serial; win.diskLabel=modelData.label; confirm.text="" } }
                    }
                    Button { text: "Refresh devices"; onClicked: { win.serial=""; installer.scan() } }
                }
                ColumnLayout {
                    Note { text: win.diskLabel+"\n"+full.text+" ("+user.text+") @ "+host.text+"\n"+lang.currentText+"  ·  "+layoutBox.currentText+"  ·  "+zone.currentText+"\nInstantWM Wayland · Silen online installation" }
                    Note { text: "Anaconda will partition and format the selected disk. Type its serial number to confirm: "+win.serial }
                    Field { id: confirm; objectName: "confirm"; placeholderText: "Disk serial number" }
                    Note { visible: !installer.validationGuest; text: "Installation is disabled on physical hardware until virtual-disk validation is complete." }
                    Item { Layout.fillHeight: true }
                }
                ColumnLayout {
                    BusyIndicator { running: win.busy }
                    Note { text: win.transcript.trim().split("\n").pop() || "Waiting for authorization…" }
                    CheckBox { id: logs; text: "Show installation log" }
                    ScrollView { Layout.fillWidth: true; Layout.fillHeight: true; visible: logs.checked
                        TextArea { text: win.transcript; readOnly: true; wrapMode: TextEdit.Wrap; font.family: "monospace" } }
                }
                ColumnLayout {
                    Note { text: win.success ? "Installation verified. Remove the live USB and restart the computer." : "Installation stopped. Keep the live system running, inspect the installation log, and check the selected disk and connection before retrying." }
                    ScrollView { Layout.fillWidth: true; Layout.fillHeight: true; visible: !win.success
                        TextArea { text: win.transcript; readOnly: true; wrapMode: TextEdit.Wrap } }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Button { text: "Back"; visible: win.step>0 && win.step<6; onClicked: win.step-- }
                Item { Layout.fillWidth: true }
                Button {
                    id: nextButton; objectName: "nextButton"; visible: win.step!==6; text: win.step===5 ? "Partition disk and install" : win.step===7 ? "Close" : "Continue"
                    enabled: win.step===1 ? installer.online : win.step===3 ? !win.errorText : win.step===4 ? !!win.serial : win.step===5 ? installer.online && installer.validationGuest && !!win.serial && confirm.text===win.serial : true
                    onClicked: {
                        if (win.step===7) { win.close(); return }
                        if (win.step===5) {
                            win.busy=true; win.step=6
                            installer.install({full:full.text,user:user.text,host:host.text,password:password.text,lang:lang.currentText,layout:layoutBox.currentText,zone:zone.currentText,serial:win.serial,confirm:confirm.text})
                            password.clear(); again.clear(); return
                        }
                        if (win.step===3) { win.serial=""; installer.scan() }
                        win.step++
                    }
                }
            }
        }
    }
}
