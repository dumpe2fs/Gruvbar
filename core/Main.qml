import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../styles"
import "../modules"

PanelWindow {
    id: windowWindow
    property var clawdSheet: null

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
    color: Theme.barBg
    BackgroundEffect.blurRegion: Region { item: windowWindow.contentItem }

    IpcHandler {
        target: "clawd"
        function play(name: string): void { mascot.play(name); }
    }

    Process {
        command: ["python3", decodeURIComponent(Qt.resolvedUrl("../scripts/clawd-sprites.py")
            .toString().replace(/^file:\/\//, ""))]
        running: true
        stdout: SplitParser {
            onRead: data => {
                try {
                    windowWindow.clawdSheet = JSON.parse(data);
                } catch (error) {
                    console.warn("Clawd sprite metadata:", error);
                }
            }
        }
    }

    Row {
        id: leftModules
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        // Modules pad 10px inside, or we can use spacing
        padding: 0
        leftPadding: 0

        Workspaces {}
        Window {
            id: title
            activeWindow: NiriService.activeWindow
        }
    }

    Row {
        id: centerModules
        anchors.centerIn: parent
        spacing: 12

        Clawd {
            id: mascot
            visible: windowWindow.visible
            visualParent: centerModules.parent
            homeX: centerModules.x + mascot.x
            homeY: centerModules.y + mascot.y
            barHeight: centerModules.parent.height
            gap: Math.round(homeX) - (leftModules.x + leftModules.width)
            rightZoneStart: centerModules.x + centerModules.width + 10 - homeX
            rightZoneEnd: rightModules.x - 10 - homeX
            titleTarget: title
            quotaTargets: claudeLimits.prankWindows
            prankTargets: ({ network, battery, memory, layout, clock })
            sheet: windowWindow.clawdSheet
            musicPlaying: NiriService.spotifyStatus === "Playing"
            track: NiriService.spotifyMetadata
            limits: claudeLimits.available ? claudeLimits.limits : []
            onActivated: Quickshell.execDetached(["kitty", "--directory", Quickshell.env("HOME"), "claude"])
        }
        Claude { id: claudeLimits }
        Spotify {}
    }

    Row {
        id: rightModules
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        rightPadding: 10

        Network { id: network }
        Battery { id: battery }
        Memory { id: memory }
        PowerProfile {}
        Mic {}
        Bell {}
        PulseAudio {}
        Layout { id: layout }
        Clock { id: clock }
        Power {}
    }
}
