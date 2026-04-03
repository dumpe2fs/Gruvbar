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
        top: 14
        left: 14
        right: 14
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
        spacing: 10

        Spotify {}
    }

    Row {
        id: rightModules
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 20
        rightPadding: 10

        Network {}
        PulseAudio {}
        Memory {}
        Layout {}
        Clock {}
    }
}
