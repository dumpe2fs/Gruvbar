import QtQuick
import Quickshell
import Quickshell.Wayland
import "../styles"
import "../modules"

PanelWindow {
    id: windowWindow

    WlrLayershell.layer: WlrLayer.Bottom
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

    height: 30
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
        PulseAudio {}
        Memory {}
        Layout {}
        Clock {}
        Power {}
    }
}
