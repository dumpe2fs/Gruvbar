import QtQuick
import Quickshell.Io
import "../styles"

Text {
    id: bellText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: dnd ? Theme.red : Theme.fg0
    width: 20  // fits the wider slashed glyph, so toggling does not shift the row
    leftPadding: 2  // glyph ink is wider than its advance, so centering lands off to the right

    property bool dnd: false

    // nf-md-bell_ring / nf-md-bell_off: same family; the slash marks DND by shape, red only repeats it
    text: dnd ? "\u{F009B}" : "\u{F009E}"

    Process {
        id: modeProc
        command: ["makoctl", "mode"]
        running: true
        stdout: StdioCollector { onStreamFinished: bellText.dnd = text.split("\n").includes("do-not-disturb") }
    }

    Process { id: toggleProc; command: ["makoctl", "mode", "-t", "do-not-disturb"]; onExited: modeProc.running = true }

    // shortcut: polls for changes made outside the bar; mako has no change signal
    Timer { interval: 3000; running: true; repeat: true; onTriggered: modeProc.running = true }

    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: toggleProc.running = true }
}
