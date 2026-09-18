pragma Singleton
import QtQuick
import Quickshell.Io

Item {
    id: niriService

    property string activeWindow: ""
    property string currentLayout: ""
    property int memoryUsage: 0
    property string networkStatus: "disconnected"
    property string networkDevice: ""
    property string networkName: ""
    property int audioVolume: 0
    property bool audioMuted: false
    property string spotifyStatus: "Stopped"
    property string spotifyMetadata: "Not running"
    property string spotifyArtUrl: ""
    property int batteryLevel: -1
    property string batteryStatus: "Unknown"

    function parseLine(data) {
        if (!data) return;
        if (data.startsWith("L:")) {
            currentLayout = data.substring(2);
        } else if (data.startsWith("W:")) {
            activeWindow = data.substring(2);
        } else if (data.startsWith("M:")) {
            memoryUsage = parseInt(data.substring(2));
        } else if (data.startsWith("N:")) {
            var parts = data.substring(2).split('|');
            if (parts.length >= 3) {
                networkStatus = parts[0];
                networkDevice = parts[1];
                networkName = parts[2];
            }
        } else if (data.startsWith("A:")) {
            var parts = data.substring(2).split('|');
            if (parts.length >= 2) {
                audioVolume = parseInt(parts[0]);
                audioMuted = parts[1] === "1";
            }
        } else if (data.startsWith("B:")) {
            var parts = data.substring(2).split('|');
            if (parts.length >= 2) {
                batteryLevel = parseInt(parts[0]);
                batteryStatus = parts[1].trim();
            }
        } else if (data.startsWith("S:")) {
            var parts = data.substring(2).split('|');
            if (parts.length >= 3) {
                spotifyStatus = parts[0].trim();
                spotifyMetadata = parts[1].trim();
                spotifyArtUrl = parts[2].trim();
            } else if (parts.length >= 2) {
                spotifyStatus = parts[0].trim();
                spotifyMetadata = parts[1].trim();
                spotifyArtUrl = "";
            }
        }
    }

    function switchLayout() {
        if (rustDaemon.running) {
            rustDaemon.write("switch\n");
        }
    }

    function spotifyCommand(cmd) {
        if (rustDaemon.running) {
            rustDaemon.write(cmd + "\n");
        }
    }

    Process {
        id: rustDaemon
        command: ["/home/user/.dotfiles/.config/quickshell/quickshell-waybar/niri-module/target/release/niri-module"]
        running: true
        stdout: SplitParser {
            onRead: data => parseLine(data)
        }
        onExited: restartTimer.start()
    }

    Timer {
        id: restartTimer
        interval: 1000
        onTriggered: rustDaemon.running = true
    }
}
