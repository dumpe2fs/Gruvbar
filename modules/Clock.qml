import QtQuick
import "../styles"

Text {
    id: clockText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    leftPadding: icon.implicitWidth + 6
    color: Theme.fg0

    // The icon is a separate item: "rewind" expects text to be exactly HH:mm:ss. JetBrains Mono lacks ◷.
    Text {
        id: icon
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -1
        text: "◷"
        font.family: "DejaVu Sans"
        font.pixelSize: clockText.font.pixelSize
        color: clockText.color
    }

    // Qt.formatDateTime format options: HH -> 24h, mm -> min, ss -> sec
    text: Qt.formatDateTime(new Date(), "HH:mm:ss")

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: clockText.text = Qt.formatDateTime(new Date(), "HH:mm:ss")
    }
}
