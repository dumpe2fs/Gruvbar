import QtQuick
import Quickshell.Io
import "../styles"

Text {
    id: memoryText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: Theme.fg0

    // warning 70, critical 90
    property int memUsage: 0

    text: "  " + memUsage + "%"

    states: [
        State {
            name: "critical"
            when: memoryText.memUsage >= 90
            PropertyChanges { target: memoryText; color: Theme.red }
        },
        State {
            name: "warning"
            when: memoryText.memUsage >= 70 && memoryText.memUsage < 90
            PropertyChanges { target: memoryText; color: Theme.yellow }
        }
    ]

    Process {
        id: memProcess
        command: ["bash", "-c", "free | awk '/Mem:/ {printf(\"%d\", $3/$2 * 100.0)}'"]
        running: false
        stdout: SplitParser {
            onRead: data => {
                memoryText.memUsage = parseInt(data)
            }
        }
    }

    Process {
        id: btopProcess
        command: ["kitty", "-e", "btop"]
        running: false
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: btopProcess.running = true
    }

    Timer {
        interval: 10000 // 10 seconds is enough for memory
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: memProcess.running = true
    }
}
