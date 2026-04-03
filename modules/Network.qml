import QtQuick
import Quickshell.Io
import "../styles"

Text {
    id: networkText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: status === "disconnected" ? Theme.orange : Theme.fg0
    textFormat: Text.StyledText

    property string status: "disconnected"
    property string interfaceName: ""
    property string essid: ""

    text: {
        var iconSize = "<font size=\"2\">" // Примерно 14px при базе 18
        if (status === "wifi") return iconSize + "</font> " + essid
        if (status === "ethernet") return iconSize + "</font> " + interfaceName
        return iconSize + "⚠</font> Disconnected"
    }

    Process {
        id: netProcess
        command: ["bash", "-c", "nmcli -t -f active,type,device,name connection show | grep '^yes' | head -n1"]
        running: false
        stdout: SplitParser {
            onRead: data => {
                var parts = data.split(":")
                if (parts.length >= 4) {
                    var type = parts[1]
                    networkText.interfaceName = parts[2]
                    networkText.essid = parts[3]
                    if (type.indexOf("wireless") !== -1) networkText.status = "wifi"
                    else if (type.indexOf("ethernet") !== -1 || type.indexOf("wired") !== -1) networkText.status = "ethernet"
                    else networkText.status = "disconnected"
                } else networkText.status = "disconnected"
            }
        }
    }

    Timer { interval: 15000; running: true; repeat: true; triggeredOnStart: true; onTriggered: netProcess.running = true }
    Process { id: clickProcess; command: ["kitty", "nmtui"]; running: false }
    MouseArea { anchors.fill: parent; onClicked: clickProcess.running = true }
}
