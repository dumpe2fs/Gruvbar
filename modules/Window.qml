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
    verticalAlignment: Text.AlignVCenter
    leftPadding: 10

    text: activeWindow.length > 30 ? activeWindow.substring(0, 27) + "…" : activeWindow
}
