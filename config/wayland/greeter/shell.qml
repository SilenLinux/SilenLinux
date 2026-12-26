import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Greetd

Scope {
    PanelWindow {
        id: screen
        color: "#050607"
        aboveWindows: true
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusiveZone: 0
        anchors {
            left: true
            right: true
            top: true
            bottom: true
        }

        property string phase: "user"
        property string message: "Sign in to continue"

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(screen.width - 80, 440)
            spacing: 16

            Text {
                text: "Silen Linux"
                color: "#e7eaed"
                font.family: "DejaVu Sans"
                font.pixelSize: 28
                font.weight: Font.Medium
                Layout.alignment: Qt.AlignHCenter
            }

            Text {
                text: screen.message
                color: screen.phase === "error" ? "#e7b2a8" : "#9db4c7"
                font.family: "DejaVu Sans"
                font.pixelSize: 14
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
            }

            TextField {
                id: nameField
                visible: screen.phase === "user"
                placeholderText: "Username"
                font.family: "DejaVu Sans"
                font.pixelSize: 16
                selectByMouse: true
                Layout.fillWidth: true
                background: Rectangle { color: "#0b0e11"; radius: 4; border.color: nameField.activeFocus ? "#9db4c7" : "#2a323a" }
                color: "#e7eaed"
                placeholderTextColor: "#6d7882"
                onAccepted: screen.submit()
            }

            TextField {
                id: secretField
                visible: screen.phase === "secret"
                placeholderText: "Password"
                echoMode: TextInput.Password
                font.family: "DejaVu Sans"
                font.pixelSize: 16
                selectByMouse: true
                Layout.fillWidth: true
                background: Rectangle { color: "#0b0e11"; radius: 4; border.color: secretField.activeFocus ? "#9db4c7" : "#2a323a" }
                color: "#e7eaed"
                placeholderTextColor: "#6d7882"
                onAccepted: screen.submit()
            }

            Button {
                text: screen.phase === "secret" ? "Sign in" : "Continue"
                Layout.fillWidth: true
                font.family: "DejaVu Sans"
                font.pixelSize: 15
                onClicked: screen.submit()
                background: Rectangle { color: parent.down ? "#7f97ab" : "#9db4c7"; radius: 4 }
                contentItem: Text {
                    text: parent.text
                    color: "#050607"
                    font: parent.font
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        function submit() {
            if (!Greetd.available) {
                phase = "error"
                message = "The login service is not available."
                return
            }
            if (phase !== "secret") {
                var name = nameField.text.trim()
                if (name.length === 0) {
                    message = "Enter a username."
                    return
                }
                message = "Checking the account"
                Greetd.createSession(name)
                return
            }
            message = "Signing in"
            Greetd.respond(secretField.text)
            secretField.text = ""
        }

        Connections {
            target: Greetd
            function onAuthMessage(text, isError, responseRequired, echoResponse) {
                if (text.length > 0)
                    screen.message = text
                if (!responseRequired)
                    return
                screen.phase = echoResponse ? "user" : "secret"
                if (screen.phase === "secret")
                    secretField.forceActiveFocus()
                else
                    nameField.forceActiveFocus()
            }
            function onAuthFailure(text) {
                screen.phase = "user"
                screen.message = text.length > 0 ? text : "Login failed"
                secretField.text = ""
                Greetd.cancelSession()
            }
            function onReadyToLaunch() {
                screen.message = "Starting the desktop"
                Greetd.launch(["/usr/libexec/silen/wayland-session"], [], true)
            }
            function onError(text) {
                screen.phase = "error"
                screen.message = text
            }
        }

        Component.onCompleted: nameField.forceActiveFocus()
    }
}
