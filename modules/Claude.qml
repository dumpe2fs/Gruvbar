pragma ComponentBehavior: Bound
import QtQuick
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

    ListModel { id: windowModel }
    property bool available: false
    property var limits: []
    readonly property var prankWindows: available ? quotas : null

    function refresh() {
        if (limitsProcess.running)
            limitsProcess.write("refresh\n");
    }

    // Update rows in place so the bar and color animations run (a new array would recreate the delegates).
    function setWindows(list) {
        limits = list;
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
            windowModel.clear();
        }
    }

    Row {
        id: limitsRow
        anchors.centerIn: parent
        spacing: 16
        height: 22

        Repeater {
            id: quotas
            model: windowModel
            ClaudeQuota {
                required property var model
                label: model.label
                remaining: model.remaining
                height: limitsRow.height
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
