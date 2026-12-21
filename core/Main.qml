import QtQuick
import Quickshell
import Quickshell.Wayland
import "../styles"
import "../modules"

PanelWindow {
    id: windowWindow

    // Stay above normal windows; let fullscreen windows cover the bar.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "waybar-quickshell"

    anchors {
        top: true
        left: true
        right: true
    }

    margins {
        top: 6
        left: 10
        right: 10
    }

    implicitHeight: 30
    color: Theme.bg1

    Row {
        id: leftModules
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        // Modules pad 10px inside, or we can use spacing
        padding: 0
        leftPadding: 0

        Workspaces {}
        Window {}
    }

    Row {
        id: centerModules
        anchors.centerIn: parent
        spacing: 6

        Claude {}
        Spotify {}
    }

    Row {
        id: rightModules
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        rightPadding: 10

        Network {}
        Battery {}
        Memory {}
        PowerProfile {}
        Mic {}
        Bell {}
        PulseAudio {}
        Layout {}
        Clock {}
        Power {}
    }
}
