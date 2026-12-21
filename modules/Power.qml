import QtQuick
import Quickshell.Io
import "../styles"

Item {
    id: powerModule
    implicitWidth: menuOpen ? menuRow.implicitWidth + powerIcon.implicitWidth + 8 : powerIcon.implicitWidth
    implicitHeight: powerIcon.implicitHeight

    property bool menuOpen: false

    // Thin power icon — U+F011 in nerd font (thin/outline feel via smaller pixelSize)
    Text {
        id: powerIcon
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 2
        color: menuOpen ? Theme.orange : Theme.gray
        text: "\uF011"

        Behavior on color {
            ColorAnimation { duration: 150 }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: powerModule.menuOpen = !powerModule.menuOpen
        }
    }

    // Inline popup: appears to the left of the power icon
    Row {
        id: menuRow
        anchors.right: powerIcon.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        visible: powerModule.menuOpen
        opacity: powerModule.menuOpen ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        // Sleep / Hibernate — moon icon 
        Text {
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 2
            color: Theme.blue
            text: "\uF186"    // nf-fa-moon_o  (thin moon)
            opacity: 0.85

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onEntered: parent.opacity = 1.0
                onExited:  parent.opacity = 0.85
                onClicked: {
                    powerModule.menuOpen = false
                    sleepProc.running = true
                }
            }
        }

        // Reboot — refresh/cycle icon
        Text {
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 2
            color: Theme.yellow
            text: "\uF021"    // nf-fa-refresh
            opacity: 0.85

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onEntered: parent.opacity = 1.0
                onExited:  parent.opacity = 0.85
                onClicked: {
                    powerModule.menuOpen = false
                    rebootProc.running = true
                }
            }
        }

        // Shutdown — power-off icon
        Text {
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 2
            color: Theme.red
            text: "\uF011"    // nf-fa-power_off
            opacity: 0.85

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onEntered: parent.opacity = 1.0
                onExited:  parent.opacity = 0.85
                onClicked: {
                    powerModule.menuOpen = false
                    shutdownProc.running = true
                }
            }
        }
    }

    // Click outside to close: covers the whole bar window, closes on any press outside this
    // module and lets the press through (accepted = false) so other modules still get it.
    MouseArea {
        id: outsideArea
        parent: powerModule.Window.contentItem
        anchors.fill: parent
        enabled: powerModule.menuOpen
        z: 1000
        onPressed: mouse => {
            mouse.accepted = false
            if (!powerModule.contains(mapToItem(powerModule, mouse.x, mouse.y)))
                powerModule.menuOpen = false
        }
    }

    // Processes
    Process {
        id: sleepProc
        command: ["systemctl", "suspend"]
        running: false
        onExited: code => { if (code !== 0) console.warn("systemctl suspend failed, exit code", code) }
    }

    Process {
        id: rebootProc
        command: ["systemctl", "reboot"]
        running: false
        onExited: code => { if (code !== 0) console.warn("systemctl reboot failed, exit code", code) }
    }

    Process {
        id: shutdownProc
        command: ["systemctl", "poweroff"]
        running: false
        onExited: code => { if (code !== 0) console.warn("systemctl poweroff failed, exit code", code) }
    }
}
