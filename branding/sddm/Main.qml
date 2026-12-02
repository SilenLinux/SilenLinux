import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#171717"

    readonly property color foreground: "#efefef"
    readonly property color muted: "#bababa"
    readonly property color outline: "#505050"
    readonly property color focusOutline: "#dedede"

    Image {
        anchors.fill: parent
        source: config.background
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    Rectangle {
        anchors.fill: parent
        color: "#111111"
        opacity: 0.52
    }

    component LoginField: TextField {
        id: field
        Layout.fillWidth: true
        implicitHeight: 40
        leftPadding: 12
        rightPadding: 12
        selectByMouse: true
        font.family: "Noto Sans"
        font.pixelSize: 14
        color: root.foreground
        placeholderTextColor: root.muted
        selectionColor: "#666666"
        selectedTextColor: "#ffffff"
        background: Rectangle {
            color: "#181818"
            border.color: field.activeFocus ? root.focusOutline : root.outline
        }
    }

    component LoginButton: Button {
        id: control
        implicitHeight: 38
        leftPadding: 12
        rightPadding: 12
        font.family: "Noto Sans"
        font.pixelSize: 13
        palette.buttonText: root.foreground
        background: Rectangle {
            color: control.down ? "#505050" : control.hovered ? "#3d3d3d" : "#303030"
            border.color: control.activeFocus ? root.focusOutline : root.outline
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(408, parent.width - 32)
        height: form.implicitHeight + 56
        color: "#232323"
        border.color: root.outline

        ColumnLayout {
            id: form
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 28
            spacing: 10

            Label {
                text: "Silen Linux"
                color: root.foreground
                font.family: "Noto Sans"
                font.pixelSize: 27
                font.weight: Font.DemiBold
                Layout.bottomMargin: 12
            }

            LoginField {
                id: userName
                text: userModel.lastUser
                placeholderText: "Username"
                Accessible.name: placeholderText
                onAccepted: password.forceActiveFocus()
            }

            LoginField {
                id: password
                placeholderText: "Password"
                Accessible.name: placeholderText
                echoMode: TextInput.Password
                onAccepted: root.login()
            }

            ComboBox {
                id: session
                Layout.fillWidth: true
                implicitHeight: 38
                model: sessionModel
                textRole: "name"
                currentIndex: sessionModel.lastIndex
                Accessible.name: "Desktop session"
                font.family: "Noto Sans"
                font.pixelSize: 13
                palette.text: root.foreground
                palette.buttonText: root.foreground
                palette.windowText: root.muted
                palette.base: "#232323"
                palette.window: "#232323"
                palette.highlight: "#505050"
                palette.highlightedText: root.foreground
                indicator: Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "▾"
                    color: root.muted
                    font.pixelSize: 14
                }
                background: Rectangle {
                    color: "#232323"
                    border.color: session.activeFocus ? root.focusOutline : root.outline
                }
            }

            LoginButton {
                text: "Sign in"
                Layout.fillWidth: true
                onClicked: root.login()
            }

            Label {
                id: message
                visible: text.length > 0
                Layout.fillWidth: true
                color: root.foreground
                font.family: "Noto Sans"
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 8
                Item { Layout.fillWidth: true }
                LoginButton {
                    text: "Restart"
                    visible: sddm.canReboot
                    onClicked: sddm.reboot()
                }
                LoginButton {
                    text: "Shut down"
                    visible: sddm.canPowerOff
                    onClicked: sddm.powerOff()
                }
            }
        }
    }

    function login() {
        if (userName.text.length === 0) {
            message.text = "Enter a username."
            userName.forceActiveFocus()
            return
        }
        message.text = ""
        sddm.login(userName.text, password.text, session.currentIndex)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            message.text = "Login failed. Check your username and password."
            password.text = ""
            password.forceActiveFocus()
        }
    }

    Component.onCompleted: {
        if (userName.text.length === 0)
            userName.forceActiveFocus()
        else
            password.forceActiveFocus()
    }
}
