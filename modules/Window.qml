import QtQuick
import "../styles"
import "../core"

Text {
    id: windowText
    font.family: Theme.fontFamily
    font.pixelSize: 16
    font.letterSpacing: -0.5
    color: Theme.fg0
    
    property string activeWindow: NiriService.activeWindow

    height: 30
    width: Math.min(implicitWidth, 420)
    verticalAlignment: Text.AlignVCenter
    leftPadding: 10
    elide: Text.ElideRight
    textFormat: Text.PlainText

    text: activeWindow

    Behavior on width {
        NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut }
    }

    SequentialAnimation {
        id: titleChange
        NumberAnimation { target: windowText; property: "opacity"; to: 0.65; duration: Theme.durFast; easing.type: Theme.easeOut }
        NumberAnimation { target: windowText; property: "opacity"; to: 1; duration: Theme.durFast; easing.type: Theme.easeOut }
    }

    onActiveWindowChanged: titleChange.restart()
}
