pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQml.Models
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Io
import Quickshell.Bluetooth
import "../styles"

Row {
    id: audioText

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volume: sink && sink.audio ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : false
    property var unavailableOutputs: []
    readonly property var nodes: Pipewire.nodes.values
    readonly property var outputs: nodes.filter(node =>
        node.audio && node.isSink && !node.isStream && unavailableOutputs.indexOf(node.name) === -1)

    readonly property bool havePc: Pipewire.defaultAudioSource?.name === "desktop_mic"
    readonly property bool haveMic: !havePc || nodes.some(node => node.name === "desktop_mic_voice")

    // Follow PipeWire between requests, including changes made outside the bar.
    property var requestedInputs: null
    property bool wantPc: requestedInputs ? requestedInputs.pc : havePc
    property bool wantMic: requestedInputs ? requestedInputs.mic : haveMic
    readonly property bool pending: wantPc !== havePc || wantMic !== haveMic
    readonly property bool failed: failureTimer.running
    property real pulseOpacity: 1

    onPendingChanged: {
        // haveMic depends on havePc. Recheck after both bindings have settled.
        if (!pending && requestedInputs) {
            Qt.callLater(() => {
                if (!pending) requestedInputs = null
            })
        }
    }

    function setInputs(mic, pc) {
        if (pending || (!mic && !pc)) return
        failureTimer.stop()
        requestedInputs = { mic, pc }
        // PipeWire can confirm before the script exits. The script serializes updates.
        inputProcess.command = [Quickshell.shellDir + "/scripts/desktop-mic.sh", "set",
                                mic ? "1" : "0", pc ? "1" : "0"]
        inputProcess.startDetached()
    }

    function outputLabel(node) {
        const name = node.description || node.nickname || node.name
        const hdmi = name.match(/HDMI\s*\/\s*DisplayPort\s*(\d+)/i)
        const label = hdmi ? "HDMI / DP " + hdmi[1]
            : name.replace(/^.*Audio Controller\s+/, "").replace(/\s*\(Stereo\)$/, "")
        return label.length > 24 ? label.slice(0, 23) + "…" : label
    }

    PwObjectTracker { objects: audioText.sink ? [audioText.sink] : [] }

    Process { id: inputProcess }

    Timer {
        interval: 3000
        running: audioText.requestedInputs !== null
        onTriggered: {
            if (!audioText.pending) return
            failureTimer.pc = audioText.wantPc !== audioText.havePc
            failureTimer.mic = audioText.wantMic !== audioText.haveMic
            failureTimer.start()
            audioText.requestedInputs = null
        }
    }

    Timer {
        id: failureTimer
        property bool pc
        property bool mic
        interval: 2000
    }

    SequentialAnimation on pulseOpacity {
        running: audioText.pending
        loops: Animation.Infinite
        NumberAnimation { from: 1; to: 0.35; duration: 600; easing.type: Easing.InOutQuad }
        NumberAnimation { from: 0.35; to: 1; duration: 600; easing.type: Easing.InOutQuad }
        onStopped: audioText.pulseOpacity = 1
    }

    Item {
        id: modeSlot
        readonly property bool shown: audioText.havePc || audioText.wantPc
        width: shown ? modeIcon.implicitWidth + 6 : 0
        height: modeIcon.implicitHeight
        opacity: shown ? 1 : 0
        visible: width > 0
        clip: true

        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Text {
            id: modeIcon
            text: "\u{F036C}"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            color: audioText.pending ? Theme.fg0 : Theme.orange
            opacity: audioText.pulseOpacity
            Behavior on color { ColorAnimation { duration: 150 } }
        }
    }

    Text {
        id: volumeLabel
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        color: audioText.muted ? Theme.gray : Theme.fg0
        leftPadding: volumeIcon.implicitWidth + 8
        text: audioText.volume + "%"

        Text {
            id: volumeIcon
            anchors.verticalCenter: parent.verticalCenter
            text: audioText.muted ? "" : (audioText.volume > 50 ? "" : "")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 4
            color: volumeLabel.color
        }

        MouseArea {
            anchors.fill: parent
            anchors.leftMargin: -modeSlot.width
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton)
                    audioText.setInputs(audioText.wantMic || audioText.wantPc, !audioText.wantPc)
                else
                    outputPopup.visible = !outputPopup.visible
            }
            onWheel: (wheel) => {
                if (wheel.angleDelta.y > 0) audioText.stepVolume(1)
                else if (wheel.angleDelta.y < 0) audioText.stepVolume(-1)
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.leftMargin: -modeSlot.width
            acceptedButtons: Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: btPopup.visible = !btPopup.visible
        }
    }

    // Bluetooth menu (right click): paired devices, connected first.
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property var btDevices: Bluetooth.devices.values.filter(device => device.paired)
        .sort((a, b) => b.connected - a.connected)
    // BlueZ reports a failed connect only as a state falling back, so detect that here.
    property var btFailed: ({})

    Timer { id: btFailureTimer; interval: 3000; onTriggered: audioText.btFailed = ({}) }

    Instantiator {
        model: Bluetooth.devices.values
        delegate: QtObject {
            id: btWatcher
            required property var modelData
            property int last: modelData.state
            readonly property int now: modelData.state
            onNowChanged: {
                if ((last === BluetoothDeviceState.Connecting && now === BluetoothDeviceState.Disconnected)
                    || (last === BluetoothDeviceState.Disconnecting && now === BluetoothDeviceState.Connected)) {
                    audioText.btFailed = Object.assign({}, audioText.btFailed, { [modelData.address]: true })
                    btFailureTimer.restart()
                }
                last = now
            }
        }
    }

    // Wheel steps arriving while wpctl runs are summed and applied in one call afterwards.
    property int volumeSteps: 0

    function stepVolume(dir) {
        volumeSteps += dir
        flushVolume()
    }

    function flushVolume() {
        if (volProc.running || volumeSteps === 0) return
        const n = volumeSteps
        volumeSteps = 0
        volProc.command = ["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@",
                           Math.abs(n) * 5 + "%" + (n > 0 ? "+" : "-")]
        volProc.running = true
    }

    Process { id: volProc; onExited: audioText.flushVolume() }

    // PipeWire nodes do not expose port availability; ask its PulseAudio bridge.
    Process {
        id: availabilityProcess
        command: ["env", "LC_ALL=C", "pactl", "--format=json", "list", "sinks"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const sinks = JSON.parse(text)
                    audioText.unavailableOutputs = sinks.filter(sink =>
                        sink.ports && sink.ports.length > 0 && sink.ports.every(port =>
                            port.availability === "not available")).map(sink => sink.name)
                } catch (error) {
                    console.warn("Could not read audio output availability:", error)
                }
            }
        }
    }

    Timer {
        interval: 2000
        running: outputPopup.visible
        repeat: true
        onTriggered: availabilityProcess.running = true
    }

    PopupWindow {
        id: outputPopup
        visible: false
        grabFocus: true
        color: Theme.bg1
        implicitWidth: 280
        implicitHeight: outputMenu.implicitHeight
        anchor.item: audioText
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        anchor.margins.top: 6
        onVisibleChanged: {
            if (visible) {
                availabilityProcess.running = true
                outputMenu.open()
            } else {
                outputMenu.close()
            }
        }

        // Qt forwards presses on other windows of this client (the bar) to the open popup and
        // swallows them, so the bar button never sees a second click. Close on that press instead.
        // On the overlay (the menu's parent, fills the window) so the rows do not hide hover from it;
        // contentItem only until the overlay exists, so the handler is never parentless and collected.
        HoverHandler { id: popupHover; parent: outputMenu.Overlay.overlay ?? outputPopup.contentItem; enabled: outputPopup.visible }

        Basic.Menu {
            id: outputMenu
            popupType: Popup.Item
            parent: outputPopup.contentItem
            x: 0
            y: 0
            width: outputPopup.width
            padding: 6
            spacing: 0
            onClosed: outputPopup.visible = false
            Overlay.onPressed: if (!popupHover.hovered) Qt.callLater(() => outputPopup.visible = false)

            background: Rectangle {
                color: Theme.bg1
            }

            Instantiator {
                model: audioText.outputs

                delegate: Basic.MenuItem {
                    id: outputItem
                    required property var modelData
                    implicitHeight: 28
                    leftPadding: 24
                    rightPadding: 8
                    text: audioText.outputLabel(modelData)
                    Accessible.name: modelData.description || modelData.nickname || modelData.name
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                    checked: audioText.sink === modelData

                    indicator: Text {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 4
                        color: Theme.orange
                        visible: outputItem.checked
                    }
                    contentItem: Text {
                        text: outputItem.text
                        textFormat: Text.PlainText
                        font: outputItem.font
                        color: outputItem.checked ? Theme.orange : outputItem.highlighted ? Theme.fg0 : Theme.gray
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    background: Item {}

                    onTriggered: Pipewire.preferredDefaultAudioSink = modelData
                }

                onObjectAdded: (index, object) => outputMenu.insertItem(index, object)
                onObjectRemoved: (index, object) => outputMenu.removeItem(object)
            }

            Basic.MenuItem {
                implicitHeight: 28
                visible: audioText.outputs.length === 0
                height: visible ? implicitHeight : 0
                enabled: false
                contentItem: Text {
                    text: "Нет устройств вывода"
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

            Text {
                text: "Вход"
                leftPadding: 6
                bottomPadding: 4
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 4
                color: Theme.gray
            }

            // CheckDelegate keeps the menu open while PipeWire confirms the change.
            Basic.CheckDelegate {
                id: micItem
                readonly property bool have: audioText.haveMic
                readonly property bool want: audioText.wantMic
                readonly property bool error: audioText.failed && failureTimer.mic
                readonly property bool waiting: have !== want

                implicitHeight: 28
                padding: 6
                leftPadding: 24
                rightPadding: 8
                text: "Микрофон"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 2
                highlighted: hovered || visualFocus
                enabled: !audioText.pending
                checked: have || want
                nextCheckState: () => checkState

                indicator: Text {
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: ""
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    visible: micItem.checked
                    opacity: micItem.waiting ? audioText.pulseOpacity : 1
                    color: micLabel.color
                }
                contentItem: Text {
                    id: micLabel
                    text: micItem.text
                    textFormat: Text.PlainText
                    font: micItem.font
                    color: micItem.error ? Theme.red : micItem.waiting ? Theme.fg0 : micItem.checked ? Theme.orange
                        : micItem.highlighted ? Theme.fg0 : Theme.gray
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
                background: Item {}

                onClicked: audioText.setInputs(!want, audioText.wantPc)
            }

            Basic.CheckDelegate {
                id: pcItem
                readonly property bool have: audioText.havePc
                readonly property bool want: audioText.wantPc
                readonly property bool error: audioText.failed && failureTimer.pc
                readonly property bool waiting: have !== want

                implicitHeight: 28
                padding: 6
                leftPadding: 24
                rightPadding: 8
                text: "Звук ПК"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 2
                highlighted: hovered || visualFocus
                enabled: !audioText.pending
                checked: have || want
                nextCheckState: () => checkState

                indicator: Text {
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: ""
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    visible: pcItem.checked
                    opacity: pcItem.waiting ? audioText.pulseOpacity : 1
                    color: pcLabel.color
                }
                contentItem: Text {
                    id: pcLabel
                    text: pcItem.text
                    textFormat: Text.PlainText
                    font: pcItem.font
                    color: pcItem.error ? Theme.red : pcItem.waiting ? Theme.fg0 : pcItem.checked ? Theme.orange
                        : pcItem.highlighted ? Theme.fg0 : Theme.gray
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
                background: Item {}

                onClicked: audioText.setInputs(audioText.wantMic, !want)
            }
        }
    }

    PopupWindow {
        id: btPopup
        visible: false
        grabFocus: true
        color: Theme.bg1
        implicitWidth: 280
        implicitHeight: btMenu.implicitHeight
        anchor.item: audioText
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        anchor.margins.top: 6
        onVisibleChanged: {
            if (visible) btMenu.open()
            else btMenu.close()
        }

        // Same close-on-press as the output menu, see there.
        HoverHandler { id: btHover; parent: btMenu.Overlay.overlay ?? btPopup.contentItem; enabled: btPopup.visible }

        Basic.Menu {
            id: btMenu
            popupType: Popup.Item
            parent: btPopup.contentItem
            x: 0
            y: 0
            width: btPopup.width
            padding: 6
            spacing: 0
            onClosed: btPopup.visible = false
            Overlay.onPressed: if (!btHover.hovered) Qt.callLater(() => btPopup.visible = false)

            background: Rectangle {
                color: Theme.bg1
            }

            // Header with the adapter power switch; the knob side is the state.
            Item {
                id: btHeader
                readonly property var adapter: audioText.btAdapter
                readonly property bool on: !!adapter
                    && (adapter.state === BluetoothAdapterState.Enabled
                        || adapter.state === BluetoothAdapterState.Enabling)
                readonly property bool switchable: !!adapter
                    && (adapter.state === BluetoothAdapterState.Enabled
                        || adapter.state === BluetoothAdapterState.Disabled)

                implicitHeight: 28

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 6
                    text: "Bluetooth" + (!btHeader.adapter ? "  нет адаптера"
                        : btHeader.adapter.state === BluetoothAdapterState.Blocked ? "  заблокирован" : "")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    color: Theme.gray
                }

                Rectangle {
                    id: btSwitch
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 14
                    color: btHeader.on ? Theme.orange : Theme.bg2
                    opacity: btHeader.switchable ? 1 : 0.4
                    Behavior on color { ColorAnimation { duration: 150 } }

                    Rectangle {
                        x: btHeader.on ? parent.width - width - 2 : 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10
                        height: 10
                        color: btHeader.on ? Theme.bg1 : Theme.gray
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: btHeader.switchable
                        cursorShape: Qt.PointingHandCursor
                        onClicked: btHeader.adapter.enabled = !btHeader.adapter.enabled
                    }
                }
            }

            Basic.MenuSeparator {
                contentItem: Rectangle { implicitHeight: 1; color: Theme.bg2 }
            }

            Instantiator {
                model: audioText.btDevices

                delegate: Basic.CheckDelegate {
                    id: btItem
                    required property var modelData
                    readonly property bool connecting: modelData.state === BluetoothDeviceState.Connecting
                    readonly property bool disconnecting: modelData.state === BluetoothDeviceState.Disconnecting
                    readonly property bool waiting: connecting || disconnecting
                    readonly property bool error: !!audioText.btFailed[modelData.address]

                    implicitHeight: 28
                    padding: 6
                    leftPadding: 24
                    rightPadding: 8
                    // Status/percent is drawn separately at the right edge so a long name elides first.
                    readonly property string status: connecting ? "подключение…"
                        : disconnecting ? "отключение…"
                        : error ? "ошибка"
                        : modelData.connected && modelData.batteryAvailable
                            ? Math.round(modelData.battery * 100) + "%" : ""
                    text: modelData.name || modelData.address
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                    highlighted: hovered || visualFocus
                    enabled: !waiting && !!audioText.btAdapter && audioText.btAdapter.enabled
                    checked: modelData.connected
                    nextCheckState: () => checkState

                    indicator: Text {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uf00c"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 4
                        visible: btItem.checked
                        color: btLabel.color
                    }
                    contentItem: Text {
                        id: btLabel
                        text: btItem.text
                        textFormat: Text.PlainText
                        font: btItem.font
                        color: btItem.error ? Theme.red : btItem.waiting ? Theme.fg0 : btItem.checked ? Theme.orange
                            : btItem.highlighted ? Theme.fg0 : Theme.gray
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        rightPadding: btStatus.text ? btStatus.implicitWidth + 8 : 0
                        Behavior on color { ColorAnimation { duration: 150 } }

                        Text {
                            id: btStatus
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: btItem.status
                            textFormat: Text.PlainText
                            font: btItem.font
                            color: btLabel.color
                        }
                    }
                    background: Item {}

                    onClicked: modelData.connected = !modelData.connected
                }

                // Two static rows (header, separator) come before the devices.
                onObjectAdded: (index, object) => btMenu.insertItem(index + 2, object)
                onObjectRemoved: (index, object) => btMenu.removeItem(object)
            }

            Basic.MenuItem {
                implicitHeight: 28
                visible: audioText.btDevices.length === 0
                height: visible ? implicitHeight : 0
                enabled: false
                contentItem: Text {
                    text: "Нет сопряжённых устройств"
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
                id: mixerItem
                implicitHeight: 28
                leftPadding: 24
                rightPadding: 8
                text: "Микшер…"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 2
                contentItem: Text {
                    text: mixerItem.text
                    textFormat: Text.PlainText
                    font: mixerItem.font
                    color: mixerItem.highlighted ? Theme.fg0 : Theme.gray
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
                background: Item {}

                onTriggered: Quickshell.execDetached(["pavucontrol"])
            }
        }
    }
}
