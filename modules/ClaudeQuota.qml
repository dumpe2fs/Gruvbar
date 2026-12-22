pragma ComponentBehavior: Bound
import QtQuick
import "../styles"

Item {
    id: quotaWindow
    required property string label
    required property real remaining
    property int prankValue: -1
    property int trackDip: 0
    property real trackShine: -1
    property int inkTilt: -8
    readonly property real perchX: track.x + track.width / 2
    readonly property real perchY: track.y + trackDip
    readonly property real inkX: remainingLabel.x
    // Left edge of the widest forged number.
    readonly property real fakeX: width - Math.ceil(forged.advanceWidth) - 3
    readonly property color windowColor: label === "7d" || label === "Weekly"
        ? Theme.purple : Theme.aqua
    readonly property color accent: remaining <= 10 ? Theme.red
        : remaining <= 25 ? Theme.yellow : windowColor
    TextMetrics {
        id: forged
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 4
        font.bold: true
        font.italic: true
        text: "999%"
    }
    width: Math.max(100, windowLabel.implicitWidth + remainingLabel.implicitWidth + 14)
    height: 22

    Text {
        id: windowLabel
        anchors.left: parent.left
        anchors.top: parent.top
        text: quotaWindow.label
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 4
        color: quotaWindow.windowColor
    }

    Text {
        id: remainingLabel
        anchors.right: parent.right
        anchors.top: parent.top
        text: Math.round(quotaWindow.remaining) + "%"
        opacity: quotaWindow.prankValue < 0 ? 1 : 0
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 4
        font.weight: Font.DemiBold
        color: quotaWindow.accent
        Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
    }

    Row {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: 1
        visible: quotaWindow.prankValue >= 0
        Repeater {
            model: (quotaWindow.prankValue + "%").split("")
            Text {
                required property int index
                required property string modelData
                text: modelData
                y: index % 2 ? 2 : 0
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 4
                font.bold: true
                font.italic: true
                rotation: quotaWindow.inkTilt + (index % 2 ? 13 : 0)
                color: "#d97757"
            }
        }
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        height: 4
        radius: 2
        transform: Translate { y: quotaWindow.trackDip }
        color: Qt.alpha(quotaWindow.accent, 0.18)

        Rectangle {
            visible: quotaWindow.prankValue < 0
            width: track.width * Math.max(0, Math.min(100, quotaWindow.remaining)) / 100
            height: parent.height
            radius: parent.radius
            color: quotaWindow.accent
            Behavior on width { NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut } }
            Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
        }
        Rectangle {
            visible: quotaWindow.trackShine >= 0
            x: Math.round(Math.max(0, track.width - width) * quotaWindow.trackShine)
            width: 6
            height: parent.height
            radius: 2
            z: 1
            color: "#fbf1c7"
        }
        Rectangle {
            visible: quotaWindow.prankValue >= 0
            width: track.width * Math.max(0, Math.min(100, quotaWindow.prankValue)) / 100
            height: parent.height
            radius: 2
            color: "#d97757"
        }
    }
}
