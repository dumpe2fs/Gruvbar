pragma Singleton
import QtQuick
import Quickshell.Io

Item {
    id: niriService

    property string activeWindow: ""
    property string currentLayout: ""

       // Stream with 'script' to trick niri into unbuffered TTY mode
    Process {
        id: eventStream
        command: ["niri", "msg", "event-stream"] 
        running: true
        stdout: SplitParser {
            onRead: data => {
                if (data.includes("Windows changed")) initialWindow.running = true
                if (data.includes("Keyboard layouts changed")) initialLayout.running = true
            }
        }
        onExited: restartTimer.start()
    }

    Timer {
        id: restartTimer
        interval: 1000
        onTriggered: eventStream.running = true
    }

    Process {
        id: initialWindow
        command: ["niri", "msg", "-j", "focused-window"]
        running: false
        stdout: SplitParser { 
            onRead: data => {
                try {
                    var win = JSON.parse(data)
                    niriService.activeWindow = win ? (win.title || "") : ""
                } catch(e) {}
            }
        }
    }

    Process {
        id: initialLayout
        command: ["niri", "msg", "-j", "keyboard-layouts"]
        running: false
        stdout: SplitParser {
            onRead: data => {
                try {
                    var kb = JSON.parse(data)
                    if (kb && kb.names && kb.current_idx !== undefined) {
                        var name = kb.names[kb.current_idx]
                        if (name.toLowerCase().includes("english")) niriService.currentLayout = "EN"
                        else if (name.toLowerCase().includes("russian")) niriService.currentLayout = "RU"
                        else niriService.currentLayout = name.substring(0, 2).toUpperCase()
                    }
                } catch(e) {}
            }
        }
    }
}
