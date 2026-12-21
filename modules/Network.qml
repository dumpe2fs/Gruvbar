import QtQuick
import Quickshell.Io
import "../styles"
import "../core"

Text {
    id: networkText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: status === "disconnected" ? Theme.orange : Theme.fg0
    textFormat: Text.StyledText

    property string status: NiriService.networkStatus
    property string interfaceName: NiriService.networkDevice
    property string essid: NiriService.networkName

    // StyledText parses markup, so SSID / interface names must be escaped to show literally
    function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }

    text: {
        var iconSize = "<font size=\"2\">"
        if (status === "wifi") return iconSize + "</font> " + esc(essid)
        if (status === "ethernet") return iconSize + "</font> " + esc(interfaceName)
        return iconSize + "⚠</font> Disconnected"
    }

    Process { id: clickProcess; command: ["kitty", "-e", "nmtui"]; running: false }
    MouseArea { anchors.fill: parent; onClicked: clickProcess.running = true }
}
