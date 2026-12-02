import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#101722"

    Image {
        anchors.fill: parent
        source: "/usr/share/plymouth/themes/silen/splash.png"
        fillMode: Image.PreserveAspectCrop
    }

    Rectangle {
        anchors.fill: parent
        color: "#101722"
        opacity: 0.38
    }

    Rectangle {
        width: 430
        height: 390
        anchors.centerIn: parent
        radius: 10
        color: "#192535"
        border.width: 1
        border.color: "#3a5266"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 30
            spacing: 14

            Text {
                text: "Silen Linux"
                color: "#e8eef4"
                font.family: "Noto Sans"
                font.pixelSize: 30
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            Text {
                text: "Sign in to continue"
                color: "#aebdca"
                font.family: "Noto Sans"
                font.pixelSize: 15
                Layout.fillWidth: true
                Layout.bottomMargin: 8
            }
            TextField {
                id: userName
                Layout.fillWidth: true
                text: userModel.lastUser
                placeholderText: "Username"
                selectByMouse: true
                color: "#e8eef4"
                placeholderTextColor: "#aebdca"
                palette.text: "#e8eef4"
                palette.placeholderText: "#aebdca"
                palette.base: "#0f1925"
                palette.highlight: "#6f9fc4"
                palette.highlightedText: "#ffffff"
                background: Rectangle {
                    radius: 4
                    color: userName.palette.base
                    border.width: 1
                    border.color: userName.activeFocus ? "#6f9fc4" : "#3a5266"
                }
            }
            TextField {
                id: password
                Layout.fillWidth: true
                placeholderText: "Password"
                echoMode: TextInput.Password
                selectByMouse: true
                color: "#e8eef4"
                placeholderTextColor: "#aebdca"
                palette.text: "#e8eef4"
                palette.placeholderText: "#aebdca"
                palette.base: "#0f1925"
                palette.highlight: "#6f9fc4"
                palette.highlightedText: "#ffffff"
                background: Rectangle {
                    radius: 4
                    color: password.palette.base
                    border.width: 1
                    border.color: password.activeFocus ? "#6f9fc4" : "#3a5266"
                }
                onAccepted: root.login()
            }
            Button {
                Layout.fillWidth: true
                text: "Sign in"
                palette.button: "#31475d"
                palette.buttonText: "#e8eef4"
                palette.dark: "#24384a"
                palette.light: "#4a6680"
                onClicked: root.login()
            }
            Text {
                id: message
                Layout.fillWidth: true
                color: "#ffb4b4"
                font.family: "Noto Sans"
                font.pixelSize: 13
                wrapMode: Text.WordWrap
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
        sddm.login(userName.text, password.text, sessionModel.lastIndex)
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
        password.forceActiveFocus()
    }
}
