import QtQuick
import Quickshell
import Quickshell.Io
import "../styles"

Item {
    id: workspaces
    height: 30
    width: label.implicitWidth + 20

    Behavior on width {
        NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut }
    }

    Process {
        id: proc
        command: [Quickshell.shellDir + "/niri-workspaces-rs/target/release/niri-workspaces"]
        running: true
        // onExited is not emitted when the binary fails to start, so watch running instead.
        onRunningChanged: {
            if (!running) {
                restartTimer.interval = workspaces.restartDelay
                restartTimer.restart()
                workspaces.restartDelay = Math.min(workspaces.restartDelay * 2, 10000)
            }
        }
        stdout: SplitParser {
            onRead: (msg) => {
                workspaces.restartDelay = 1000
                try {
                    var obj = JSON.parse(msg)
                    var text = obj.text || ""
                    // Convert Pango-style spans to QML-compatible font tags
                    text = text.replace(/<span\s+style=['"]color:\s*([^'"]+)['"]>/g, '<font color="$1">')
                               .replace(/<span\s+color=['"]([^'"]+)['"]>/g, '<font color="$1">')
                               .replace(/<\/span>/g, '</font>')
                    if (label.text !== text) {
                        label.text = text
                        contentChange.restart()
                    }
                    workspaces.tooltipText = obj.tooltip || ""
                } catch(e) {
                    label.text = msg
                }
            }
        }
    }

    property string tooltipText: ""
    property int restartDelay: 1000

    Timer {
        id: restartTimer
        onTriggered: proc.running = true
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: mouse.containsMouse ? Theme.hoverBg : "transparent"

        Behavior on color {
            ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut }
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

        SequentialAnimation {
            id: contentChange
            NumberAnimation { target: label; property: "opacity"; to: 0.65; duration: Theme.durFast; easing.type: Theme.easeOut }
            NumberAnimation { target: label; property: "opacity"; to: 1; duration: Theme.durFast; easing.type: Theme.easeOut }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
