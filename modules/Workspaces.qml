import QtQuick
import Quickshell.Io
import "../styles"

Item {
    id: workspaces
    height: 30
    width: label.implicitWidth + 20

    Process {
        id: proc
        command: ["/home/user/niri-workspaces-rs/target/release/niri-workspaces"]
        running: true
        stdout: SplitParser {
            onRead: (msg) => {
                label.text = msg
            }
        }
    }

    Text {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 10
        textFormat: Text.StyledText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        color: Theme.fg0
        text: "..."
    }
}
