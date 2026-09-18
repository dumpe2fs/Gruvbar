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

    // Click outside to close
    MouseArea {
        id: outsideArea
        anchors.fill: parent
        enabled: powerModule.menuOpen
        z: -1
        onClicked: powerModule.menuOpen = false
    }

    // Processes
    Process {
        id: sleepProc
        command: ["systemctl", "suspend"]
        running: false
    }

    Process {
        id: rebootProc
        command: ["systemctl", "reboot"]
        running: false
    }

    Process {
        id: shutdownProc
        command: ["systemctl", "poweroff"]
        running: false
    }
}
