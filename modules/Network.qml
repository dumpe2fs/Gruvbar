import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQml.Models
import Quickshell
import Quickshell.Io
import "../styles"
import "../core"

Text {
    id: networkText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: status === "disconnected" ? Theme.orange : "#83a598"
    textFormat: Text.PlainText
    leftPadding: icon.implicitWidth + 6

    property string status: NiriService.networkStatus
    property string interfaceName: NiriService.networkDevice
    property string essid: NiriService.networkName

    text: status === "wifi" ? essid : status === "ethernet" ? interfaceName : "Disconnected"

    // JetBrains Mono lacks some of these glyphs; the offset centers them on the capitals.
    Text {
        id: icon
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -1
        text: networkText.status === "wifi" ? "◈" : networkText.status === "ethernet" ? "▣" : "⚠"
        font.family: "DejaVu Sans"
        font.pixelSize: networkText.font.pixelSize
        color: networkText.color
    }

    Process { id: clickProcess; command: ["kitty", "-e", "nmtui"]; running: false }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; onClicked: clickProcess.running = true }

    // Wi-Fi menu (left click): visible networks, current first.
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: wifiPopup.visible = !wifiPopup.visible
    }

    property var wifiNetworks: []
    property var wifiSaved: []
    property bool wifiOn: true
    property string wifiConnecting: ""
    property string wifiFailed: ""

    // nmcli -t separates fields with ':' and escapes ':' and '\\' inside values with '\\'.
    function nmFields(line) {
        const out = [""]
        for (let i = 0; i < line.length; i++) {
            if (line[i] === "\\" && i + 1 < line.length) out[out.length - 1] += line[++i]
            else if (line[i] === ":") out.push("")
            else out[out.length - 1] += line[i]
        }
        return out
    }

    // IN-USE,SSID,SIGNAL,SECURITY rows -> one entry per SSID (strongest), current first, max 10.
    function parseWifi(text) {
        const best = {}
        for (const line of text.split("\n")) {
            const f = nmFields(line)
            if (f.length < 4 || !f[1]) continue
            const net = { ssid: f[1], active: f[0] === "*", signal: parseInt(f[2]) || 0,
                          secure: f[3] !== "" && f[3] !== "--" }
            const old = best[net.ssid]
            if (old) {
                net.active = net.active || old.active
                if (old.signal > net.signal) { net.signal = old.signal; net.secure = old.secure }
            }
            best[net.ssid] = net
        }
        return Object.values(best).sort((a, b) => b.active - a.active || b.signal - a.signal).slice(0, 10)
    }

    function wifiConnect(net) {
        // shortcut: a saved profile is matched by name == SSID (NM's default naming); renamed profiles go to nmtui.
        if (wifiSaved.indexOf(net.ssid) !== -1) {
            wifiFailed = ""
            wifiConnecting = net.ssid
            wifiUpProc.command = ["nmcli", "connection", "up", "id", net.ssid]
            wifiUpProc.running = true
        } else {
            // Password prompts belong in a terminal, not the bar.
            Quickshell.execDetached(["kitty", "-e", "nmtui", "connect", net.ssid])
            wifiPopup.visible = false
        }
    }

    function wifiRefresh() {
        wifiListProc.running = true
        wifiSavedProc.running = true
        wifiRadioProc.running = true
    }

    Process {
        id: wifiListProc
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "no"]
        stdout: StdioCollector { onStreamFinished: networkText.wifiNetworks = networkText.parseWifi(text) }
    }
    Process {
        id: wifiSavedProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: networkText.wifiSaved = text.split("\n").map(networkText.nmFields)
                .filter(f => f[1] === "802-11-wireless").map(f => f[0])
        }
    }
    Process {
        id: wifiRadioProc
        command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector { onStreamFinished: networkText.wifiOn = text.trim() === "enabled" }
    }
    Process { id: wifiRadioSetProc; onExited: networkText.wifiRefresh() }
    Process { id: wifiRescanProc; command: ["nmcli", "device", "wifi", "rescan"]; onExited: wifiRescanTimer.restart() }
    // Rescan results arrive a few seconds after the request returns.
    Timer { id: wifiRescanTimer; interval: 3000; onTriggered: if (wifiPopup.visible) wifiListProc.running = true }
    Process {
        id: wifiUpProc
        onExited: exitCode => {
            if (exitCode !== 0) {
                networkText.wifiFailed = networkText.wifiConnecting
                wifiFailureTimer.restart()
            }
            networkText.wifiConnecting = ""
            networkText.wifiRefresh()
        }
    }
    Timer { id: wifiFailureTimer; interval: 3000; onTriggered: networkText.wifiFailed = "" }

    PopupWindow {
        id: wifiPopup
        visible: false
        grabFocus: true
        color: Theme.bg1
        implicitWidth: 280
        implicitHeight: wifiMenu.implicitHeight
        anchor.item: networkText
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        anchor.margins.top: 6
        onVisibleChanged: {
            if (visible) {
                networkText.wifiRefresh()
                wifiRescanProc.running = true
                wifiMenu.open()
            } else {
                wifiMenu.close()
            }
        }

        // Same close-on-press as the audio menus (PulseAudio.qml), see there.
        HoverHandler { id: wifiHover; parent: wifiMenu.Overlay.overlay ?? wifiPopup.contentItem; enabled: wifiPopup.visible }

        Basic.Menu {
            id: wifiMenu
            popupType: Popup.Item
            parent: wifiPopup.contentItem
            x: 0
            y: 0
            width: wifiPopup.width
            padding: 6
            spacing: 0
            onClosed: wifiPopup.visible = false
            Overlay.onPressed: if (!wifiHover.hovered) Qt.callLater(() => wifiPopup.visible = false)

            background: Rectangle {
                color: Theme.bg1
            }

            // Header with the radio switch; the knob side is the state.
            Item {
                id: wifiHeader
                readonly property bool switchable: !wifiRadioSetProc.running
                implicitHeight: 28

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 6
                    text: "Wi-Fi"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    color: Theme.gray
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 14
                    color: networkText.wifiOn ? Theme.orange : Theme.bg2
                    opacity: wifiHeader.switchable ? 1 : 0.4
                    Behavior on color { ColorAnimation { duration: 150 } }

                    Rectangle {
                        x: networkText.wifiOn ? parent.width - width - 2 : 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10
                        height: 10
                        color: networkText.wifiOn ? Theme.bg1 : Theme.gray
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: wifiHeader.switchable
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            wifiRadioSetProc.command = ["nmcli", "radio", "wifi", networkText.wifiOn ? "off" : "on"]
                            wifiRadioSetProc.running = true
                        }
                    }
                }
            }

            Basic.MenuSeparator {
                contentItem: Rectangle { implicitHeight: 1; color: Theme.bg2 }
            }

            Instantiator {
                model: networkText.wifiOn ? networkText.wifiNetworks : []

                delegate: Basic.CheckDelegate {
                    id: wifiItem
                    required property var modelData
                    readonly property bool waiting: networkText.wifiConnecting === modelData.ssid
                    readonly property bool error: networkText.wifiFailed === modelData.ssid

                    implicitHeight: 28
                    padding: 6
                    leftPadding: 24
                    rightPadding: 8
                    // Status/signal is drawn separately at the right edge so a long name elides first.
                    readonly property string status: waiting ? "подключение…" : error ? "ошибка"
                        : (modelData.secure ? "\uf023 " : "") + modelData.signal + "%"
                    text: modelData.ssid
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                    highlighted: hovered || visualFocus
                    enabled: !networkText.wifiConnecting && !modelData.active
                    checked: modelData.active
                    nextCheckState: () => checkState

                    indicator: Text {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uf00c"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 4
                        visible: wifiItem.checked
                        color: wifiLabel.color
                    }
                    contentItem: Text {
                        id: wifiLabel
                        text: wifiItem.text
                        textFormat: Text.PlainText
                        font: wifiItem.font
                        color: wifiItem.error ? Theme.red : wifiItem.waiting ? Theme.fg0 : wifiItem.checked ? Theme.orange
                            : wifiItem.highlighted ? Theme.fg0 : Theme.gray
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        rightPadding: wifiStatus.implicitWidth + 8
                        Behavior on color { ColorAnimation { duration: 150 } }

                        Text {
                            id: wifiStatus
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: wifiItem.status
                            textFormat: Text.PlainText
                            font: wifiItem.font
                            color: wifiLabel.color
                        }
                    }
                    background: Item {}

                    onClicked: networkText.wifiConnect(modelData)
                }

                // Two static rows (header, separator) come before the networks.
                onObjectAdded: (index, object) => wifiMenu.insertItem(index + 2, object)
                onObjectRemoved: (index, object) => wifiMenu.removeItem(object)
            }

            Basic.MenuItem {
                implicitHeight: 28
                visible: !networkText.wifiOn || networkText.wifiNetworks.length === 0
                height: visible ? implicitHeight : 0
                enabled: false
                contentItem: Text {
                    text: networkText.wifiOn ? "Нет сетей" : "Wi-Fi выключен"
                    color: Theme.gray
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    verticalAlignment: Text.AlignVCenter
                }
                background: Item {}
            }

            Basic.MenuSeparator {
                contentItem: Rectangle { implicitHeight: 1; color: Theme.bg2 }
            }

            Basic.MenuItem {
                id: wifiSettingsItem
                implicitHeight: 28
                leftPadding: 24
                rightPadding: 8
                text: "Настройки сети…"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 2
                contentItem: Text {
                    text: wifiSettingsItem.text
                    textFormat: Text.PlainText
                    font: wifiSettingsItem.font
                    color: wifiSettingsItem.highlighted ? Theme.fg0 : Theme.gray
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
                background: Item {}

                onTriggered: Quickshell.execDetached(["nm-connection-editor"])
            }
        }
    }
}
