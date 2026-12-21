import QtQuick
import QtQuick.Controls
import Quickshell.Services.Pipewire
import "../styles"

Text {
    id: micText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: muted ? Theme.red : Theme.fg0
    leftPadding: muted ? 0 : 5  // glyph ink is wider than its advance, so centering would clip the slash

    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool muted: source && source.audio ? source.audio.muted : false
    readonly property var links: Pipewire.linkGroups.values
    // Active link from an Audio/Source (sink .monitor captures come from the sink node) into an app stream.
    // Skipped: desktop_mic_* loopbacks (desktop-mic.sh), peak meters (stream.monitor, e.g. pavucontrol),
    // bluez_capture_internal (not AudioInStream). Corked or idle streams leave the link paused/init.
    readonly property var apps: links
        .filter(g => g.state === PwLinkState.Active && g.source?.type === PwNodeType.AudioSource
            && g.target?.type === PwNodeType.AudioInStream && g.target.properties["stream.monitor"] !== "true"
            && !g.target.name.startsWith("desktop_mic"))
        .map(g => g.target.properties["application.name"] || g.target.name)
    readonly property bool recording: apps.length > 0

    // nf-fa-microphone / nf-fa-microphone_slash: same family, the crossed mic marks mute by shape
    text: muted ? "\uf131" : "\uf130"

    width: recording ? 22 : 0  // fits the wider slashed glyph, so muting does not shift the row
    visible: width > 0
    clip: true
    Behavior on width { NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut } }

    // Link state and stream properties are only filled in for tracked objects.
    PwObjectTracker { objects: (micText.source ? [micText.source] : []).concat(micText.links, micText.links.map(g => g.target)) }

    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true }

    ToolTip {
        id: tip
        visible: micText.recording && mouse.containsMouse
        delay: 400
        padding: 10
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 4
        contentItem: Text { text: "Микрофон: " + [...new Set(micText.apps)].join(", "); font: tip.font; color: Theme.fg0 }
        background: Item {}
    }
}
