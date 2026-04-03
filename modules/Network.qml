import QtQuick
import Quickshell.Io
import "../styles"

Text {
    id: networkText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    
    // connected defaults to Theme.fg0, disconnected Theme.orange
    color: status === "disconnected" ? Theme.orange : Theme.fg0

    property string status: "disconnected" // wifi, ethernet, disconnected
    property string interfaceName: ""
    property string essid: ""

    text: {
        if (status === "wifi") return "  " + essid
        if (status === "ethernet") return "  " + interfaceName
        return "⚠  Disconnected"
    }

    Process {
        id: netProcess
        // Using nmcli to get current active connection
        command: ["bash", "-c", "nmcli -t -f active,type,device,name connection show | grep '^yes' | head -n1"]
        running: false
        stdout: SplitParser {
            onRead: data => {
                // Expected format: "yes:802-11-wireless:wlan0:MyNetwork"
                var parts = data.split(":")
                if (parts.length >= 4) {
                    var type = parts[1]
                    networkText.interfaceName = parts[2]
                    networkText.essid = parts[3]
                    
                    if (type.indexOf("wireless") !== -1) {
                        networkText.status = "wifi"
                    } else if (type.indexOf("ethernet") !== -1 || type.indexOf("wired") !== -1) {
                        networkText.status = "ethernet"
                    } else {
                        networkText.status = "disconnected"
                    }
                } else {
                    networkText.status = "disconnected"
                }
            }
        }
    }

    Timer {
        interval: 15000 // 15 seconds is enough for network
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: netProcess.running = true
    }

    Process {
        id: clickProcess
        command: ["kitty", "nmtui"]
        running: false
    }

    MouseArea {
        anchors.fill: parent
        onClicked: clickProcess.running = true
    }
}
