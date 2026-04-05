import QtQuick
import Quickshell.Io
import "../styles"
import "../core"

Text {
    id: layoutText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: Theme.fg0

    text: NiriService.currentLayout

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: NiriService.switchLayout()
    }
}
