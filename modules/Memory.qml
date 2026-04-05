import QtQuick
import Quickshell.Io
import "../styles"
import "../core"

Text {
    id: memoryText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: Theme.fg0
    textFormat: Text.StyledText

    property int memUsage: NiriService.memoryUsage

    text: "<font size=\"2\"></font> " + memUsage + "%"

    states: [
        State { name: "critical"; when: memoryText.memUsage >= 90; PropertyChanges { target: memoryText; color: Theme.red } },
        State { name: "warning"; when: memoryText.memUsage >= 70 && memoryText.memUsage < 90; PropertyChanges { target: memoryText; color: Theme.yellow } }
    ]

    Process { id: btopProcess; command: ["kitty", "-e", "btop"]; running: false }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: btopProcess.running = true }
}
