import QtQuick
import Quickshell.Io
import "../styles"

Item {
    id: workspaces
    height: 30
    width: label.implicitWidth + 20

    Process {
        id: proc
        command: ["/home/user/.config/quickshell/quickshell-waybar/niri-workspaces-rs/target/release/niri-workspaces"]
        running: true
        stdout: SplitParser {
            onRead: (msg) => {
                try {
                    var obj = JSON.parse(msg)
                    var text = obj.text || ""
                    // Convert Pango-style spans to QML-compatible font tags
                    text = text.replace(/<span\s+style=['"]color:\s*([^'"]+)['"]>/g, '<font color="$1">')
                               .replace(/<span\s+color=['"]([^'"]+)['"]>/g, '<font color="$1">')
                               .replace(/<\/span>/g, '</font>')
                    label.text = text
                    workspaces.tooltipText = obj.tooltip || ""
                } catch(e) {
                    label.text = msg
                }
            }
        }
    }

    property string tooltipText: ""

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

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
    }
}
