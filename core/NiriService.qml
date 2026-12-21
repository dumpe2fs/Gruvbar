pragma Singleton
import QtQuick
import Quickshell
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
    property double daemonStartedAt: Date.now()

    // Reverses the daemon's field escaping: \\ -> \, \p -> |, \n -> LF, \r -> CR
    function unesc(s) {
        return s.replace(/\\(.)/g, function(m, c) {
            return c === "n" ? "\n" : c === "r" ? "\r" : c === "p" ? "|" : c;
        });
    }

    function parseLine(data) {
        if (!data) return;
        if (data.startsWith("L:")) {
            currentLayout = unesc(data.substring(2));
        } else if (data.startsWith("W:")) {
            activeWindow = unesc(data.substring(2));
        } else if (data.startsWith("M:")) {
            memoryUsage = parseInt(data.substring(2));
        } else if (data.startsWith("N:")) {
            var parts = data.substring(2).split('|');
            if (parts.length >= 3) {
                networkStatus = parts[0];
                networkDevice = unesc(parts[1]);
                networkName = unesc(parts[2]);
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
                spotifyStatus = unesc(parts[0]).trim();
                spotifyMetadata = unesc(parts[1]).trim();
                spotifyArtUrl = unesc(parts[2]).trim();
            } else if (parts.length >= 2) {
                spotifyStatus = unesc(parts[0]).trim();
                spotifyMetadata = unesc(parts[1]).trim();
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
        command: [Quickshell.shellDir + "/niri-module/target/release/niri-module"]
        running: true
        stdout: SplitParser {
            onRead: data => parseLine(data)
        }
        // running goes false on exit AND on failed start (onExited is not emitted then)
        onRunningChanged: {
            if (running) {
                niriService.daemonStartedAt = Date.now();
                return;
            }
            // backoff: double the delay while the daemon dies quickly, reset after a stable run
            restartTimer.interval = Date.now() - niriService.daemonStartedAt > 30000
                ? 1000 : Math.min(restartTimer.interval * 2, 30000);
            restartTimer.start();
        }
    }

    Timer {
        id: restartTimer
        interval: 1000
        onTriggered: if (!rustDaemon.running) rustDaemon.running = true
    }
}
