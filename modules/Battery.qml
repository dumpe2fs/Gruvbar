import QtQuick
import "../styles"
import "../core"

Text {
    id: batteryText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
    color: Theme.fg0

    text: NiriService.batteryLevel >= 0 ? " " + NiriService.batteryLevel + "%" : ""
}
