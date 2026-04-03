import QtQuick
import Quickshell.Io
import "../styles"
import "../core"

Text {
    id: layoutText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: Theme.fg0

    text: NiriService.currentLayout

    Process {
        id: switchProcess
        command: ["niri", "msg", "action", "switch-layout", "next"]
        running: false
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: switchProcess.running = true
    }
}
