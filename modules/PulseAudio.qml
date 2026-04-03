import QtQuick
import Quickshell.Io
import "../styles"

Text {
    id: audioText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    
    // Default color uses Theme.fg0, unless muted (handled below)
    color: muted ? Theme.gray : Theme.fg0

    property int volume: 0
    property bool muted: false

    text: (muted ? "" : (volume > 50 ? "" : "")) + "  " + volume + "%"

    Process {
        id: audioProcess
        command: ["bash", "-c", "wpctl get-volume @DEFAULT_AUDIO_SINK@"]
        running: false
        stdout: SplitParser {
            onRead: data => {
                if (data.indexOf("[MUTED]") !== -1) {
                    audioText.muted = true
                } else {
                    audioText.muted = false
                }
                var volStr = data.replace("Volume:", "").replace("[MUTED]", "").trim()
                audioText.volume = Math.round(parseFloat(volStr) * 100)
            }
        }
    }

    // Reactive update using pactl subscribe
    Process {
        id: audioStream
        command: ["bash", "-c", "stdbuf -oL pactl subscribe | grep --line-buffered \"sink\""]
        running: true
        stdout: SplitParser {
            onRead: data => {
                audioProcess.running = true
            }
        }
    }

    // Initial update
    Component.onCompleted: audioProcess.running = true

    Process {
        id: clickProcess
        command: ["pavucontrol"]
        running: false
    }

    Process {
        id: volUpProc
        command: ["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%+"]
        running: false
    }

    Process {
        id: volDownProc
        command: ["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%-"]
        running: false
    }

    MouseArea {
        anchors.fill: parent
        onClicked: clickProcess.running = true
        onWheel: (wheel) => {
            if (wheel.angleDelta.y > 0) {
                volUpProc.running = true
                audioProcess.running = true
            } else if (wheel.angleDelta.y < 0) {
                volDownProc.running = true
                audioProcess.running = true
            }
        }
    }
}
