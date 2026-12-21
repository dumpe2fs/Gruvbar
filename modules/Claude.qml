import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../styles"

Item {
    id: claudeModule
    implicitWidth: available ? limitsRow.implicitWidth : 0
    implicitHeight: 30
    visible: opacity > 0
    opacity: available ? 1 : 0
    clip: true

    Behavior on opacity { NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut } }
    Behavior on implicitWidth { NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut } }

    property var windows: []
    ListModel { id: windowModel }
    property bool available: false
    property double updatedAt: 0

    function refresh() {
        if (limitsProcess.running)
            limitsProcess.write("refresh\n");
    }

    // Update rows in place so the bar and color animations run (a new array would recreate the delegates).
    function setWindows(list) {
        windows = list;
        while (windowModel.count > list.length)
            windowModel.remove(windowModel.count - 1);
        for (let i = 0; i < list.length; i++) {
            const row = { label: list[i].label, remaining: list[i].remaining };
            if (i < windowModel.count)
                windowModel.set(i, row);
            else
                windowModel.append(row);
        }
    }

    // Keep the content while the badge fades out; drop it once it is invisible.
    function hideLimits() {
        available = false;
    }

    onOpacityChanged: {
        if (opacity === 0 && !available) {
            windows = [];
            windowModel.clear();
            updatedAt = 0;
        }
    }

    function resetText(timestamp) {
        if (typeof timestamp !== "number" || timestamp <= 0)
            return "время сброса неизвестно";
        return "сброс " + Qt.formatDateTime(new Date(timestamp * 1000), "dd.MM HH:mm");
    }

    function tooltipText() {
        let lines = ["Claude — осталось от лимита"];
        for (let window of windows)
            lines.push(window.label + ": " + Math.round(window.remaining) + "% · " + resetText(window.resetsAt));
        if (updatedAt > 0)
            lines.push("Обновлено: " + Qt.formatDateTime(new Date(updatedAt * 1000), "HH:mm:ss"));
        lines.push("Нажмите для обновления");
        return lines.join("\n");
    }

    Row {
        id: limitsRow
        anchors.centerIn: parent
        spacing: 16
        height: 22

        Repeater {
            model: windowModel
            Item {
                id: quotaWindow
                required property var model
                readonly property color windowColor: model.label === "7d" || model.label === "Weekly"
                    ? Theme.purple : Theme.aqua
                readonly property color accent: model.remaining <= 10 ? Theme.red
                    : model.remaining <= 25 ? Theme.yellow : windowColor
                width: Math.max(100, windowLabel.implicitWidth + remainingLabel.implicitWidth + 14)
                height: limitsRow.height

                Text {
                    id: windowLabel
                    anchors.left: parent.left
                    anchors.top: parent.top
                    text: quotaWindow.model.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    color: quotaWindow.windowColor
                }

                Text {
                    id: remainingLabel
                    anchors.right: parent.right
                    anchors.top: parent.top
                    text: Math.round(quotaWindow.model.remaining) + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    font.weight: Font.DemiBold
                    color: quotaWindow.accent
                    Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
                }

                Rectangle {
                    id: track
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 1
                    height: 4
                    radius: 2
                    color: Qt.alpha(quotaWindow.accent, 0.18)

                    Rectangle {
                        width: track.width * Math.max(0, Math.min(100, quotaWindow.model.remaining)) / 100
                        height: parent.height
                        radius: parent.radius
                        color: quotaWindow.accent
                        Behavior on width { NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut } }
                        Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
                    }
                }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: claudeModule.available
        cursorShape: Qt.PointingHandCursor
        onPressed: claudeModule.refreshing = true
        onReleased: claudeModule.refreshing = false
        onCanceled: claudeModule.refreshing = false
        onClicked: claudeModule.refresh()
    }

    property bool refreshing: false
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: mouse.pressed || claudeModule.refreshing ? Theme.hoverBg : mouse.containsMouse ? Qt.alpha(Theme.hoverBg, 0.45) : "transparent"
        z: -1
        Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
    }

    ToolTip {
        id: quotaTooltip
        visible: claudeModule.available && mouse.containsMouse
        delay: 400
        text: claudeModule.tooltipText()
        padding: 10
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 4
        contentItem: Text {
            text: claudeModule.tooltipText()
            font: quotaTooltip.font
            color: Theme.fg0
            lineHeight: 1.3
        }
        background: Item {}
    }

    Process {
        id: limitsProcess
        command: ["python3", Qt.resolvedUrl("../scripts/claude-limits.py").toString().replace(/^file:\/\//, ""), "--watch"]
        running: true
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => {
                try {
                    const result = JSON.parse(data);
                    if (result.ok) {
                        claudeModule.setWindows(result.windows);
                        claudeModule.updatedAt = result.updatedAt;
                        claudeModule.available = true;
                    } else {
                        claudeModule.hideLimits();
                    }
                } catch (error) {
                    claudeModule.hideLimits();
                }
            }
        }
        onExited: claudeModule.hideLimits()
    }

    Timer {
        interval: 5000
        running: !limitsProcess.running
        repeat: true
        onTriggered: limitsProcess.running = true
    }
}
