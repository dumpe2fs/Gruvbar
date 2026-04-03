import QtQuick
import "../styles"

Text {
    id: clockText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    font.bold: true
    color: Theme.fg0
    
    // Qt.formatDateTime format options: HH -> 24h, mm -> min, ss -> sec
    text: Qt.formatDateTime(new Date(), "HH:mm:ss")

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: clockText.text = Qt.formatDateTime(new Date(), "HH:mm:ss")
    }
}
