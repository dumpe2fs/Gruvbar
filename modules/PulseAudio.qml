import QtQuick
import Quickshell.Io
import "../styles"
import "../core"

Text {
    id: audioText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: muted ? Theme.gray : Theme.fg0
    textFormat: Text.StyledText

    property int volume: NiriService.audioVolume
    property bool muted: NiriService.audioMuted

    text: "<font size=\"2\">" + (muted ? "" : (volume > 50 ? "" : "")) + "</font> " + volume + "%"

    Process { id: clickProcess; command: ["pavucontrol"]; running: false }
    Process { id: volUpProc; command: ["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%+"]; running: false }
    Process { id: volDownProc; command: ["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%-"]; running: false }

    MouseArea {
        anchors.fill: parent
        onClicked: clickProcess.running = true
        onWheel: (wheel) => {
            if (wheel.angleDelta.y > 0) volUpProc.running = true
            else if (wheel.angleDelta.y < 0) volDownProc.running = true
        }
    }
}
