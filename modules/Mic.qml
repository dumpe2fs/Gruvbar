import QtQuick
import Quickshell.Services.Pipewire
import "../styles"

Text {
    id: micText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: muted ? Theme.red : Theme.fg0
    width: 22  // fits the wider slashed glyph, so muting does not shift the row
    leftPadding: muted ? 0 : 5  // glyph ink is wider than its advance, so centering would clip the slash

    // Every real mic, not just the default: apps can record from any of them.
    // desktop_mic (desktop-mic.sh) is a virtual mix fed by these, so it is left alone.
    readonly property var mics: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioSource && n.name !== "desktop_mic")
    readonly property bool muted: mics.length > 0 && mics.every(n => n.audio?.muted)

    function toggle() {
        const mute = !muted  // muted changes while the loop runs
        mics.forEach(n => { if (n.audio) n.audio.muted = mute })
    }

    // nf-fa-microphone / nf-fa-microphone_slash: same family, the crossed mic marks mute by shape
    text: muted ? "\uf131" : "\uf130"

    PwObjectTracker { objects: micText.mics }

    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: micText.toggle() }
}
