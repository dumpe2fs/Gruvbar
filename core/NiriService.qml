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
        }
    }

    function switchLayout() {
        if (rustDaemon.running) {
            rustDaemon.write("switch\n");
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
