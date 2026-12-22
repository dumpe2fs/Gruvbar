import QtQuick
import "../styles"

Text {
    id: windowText
    font.family: Theme.fontFamily
    font.pixelSize: 16
    font.letterSpacing: -0.5
    color: Theme.fg0
    
    property string activeWindow: ""
    property rect stolenCell: Qt.rect(0, 0, 0, 0)

    function letterToSteal(last = false): var {
        const visibleText = lineMetrics.elidedText;
        let index = visibleText.length - 1;
        while (index >= 0 && visibleText[index].toLowerCase() === visibleText[index].toUpperCase())
            index--;
        if (index < 0 || activeWindow[index] !== visibleText[index])
            return null;
        if (!last && index > 0 && visibleText[index - 1].toLowerCase() !== visibleText[index - 1].toUpperCase())
            index--;
        prefix.text = visibleText.slice(0, index);
        const from = Math.round(prefix.advanceWidth);
        prefix.text += visibleText[index];
        const to = Math.round(prefix.advanceWidth);
        return {
            glyph: visibleText[index],
            cell: Qt.rect(leftPadding + from, Math.floor((height - contentHeight) / 2),
                Math.max(1, to - from), Math.ceil(contentHeight))
        };
    }

    height: 30
    width: Math.min(implicitWidth, 420)
    verticalAlignment: Text.AlignVCenter
    leftPadding: 10
    elide: Text.ElideRight
    textFormat: Text.PlainText

    text: activeWindow

    TextMetrics {
        id: lineMetrics
        font: windowText.font
        text: windowText.activeWindow
        elide: Qt.ElideRight
        elideWidth: Math.max(0, windowText.width - windowText.leftPadding)
    }

    TextMetrics {
        id: prefix
        font: windowText.font
    }

    Rectangle {
        visible: width > 0
        x: windowText.stolenCell.x
        y: windowText.stolenCell.y
        width: windowText.stolenCell.width
        height: windowText.stolenCell.height
        color: Theme.bg1
    }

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
