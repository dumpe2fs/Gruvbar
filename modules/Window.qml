import QtQuick
import "../styles"

Text {
    id: windowText
    font.family: Theme.fontFamily
    font.pixelSize: 16
    font.letterSpacing: -0.5
    color: Theme.fg0
    
    property string activeWindow: ""
    property int stolenIndex: -1

    function letterToSteal(last = false): var {
        const visibleText = lineMetrics.elidedText;
        let index = visibleText.length - 1;
        while (index >= 0 && visibleText[index].toLowerCase() === visibleText[index].toUpperCase())
            index--;
        if (index < 0 || activeWindow[index] !== visibleText[index])
            return null;
        if (!last && index > 0 && visibleText[index - 1].toLowerCase() !== visibleText[index - 1].toUpperCase())
            index--;
        return { glyph: visibleText[index], index };
    }

    height: 30
    width: Math.min(implicitWidth, 420)
    verticalAlignment: Text.AlignVCenter
    leftPadding: 10
    elide: Text.ElideRight
    textFormat: Text.PlainText

    text: stolenIndex >= 0 && stolenIndex < activeWindow.length
        ? activeWindow.slice(0, stolenIndex) + " " + activeWindow.slice(stolenIndex + 1)
        : activeWindow

    TextMetrics {
        id: lineMetrics
        font: windowText.font
        text: windowText.activeWindow
        elide: Qt.ElideRight
        elideWidth: Math.max(0, windowText.width - windowText.leftPadding)
    }

    Behavior on width {
        NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut }
    }

    SequentialAnimation {
        id: titleChange
        NumberAnimation { target: windowText; property: "opacity"; to: 0.65; duration: Theme.durFast; easing.type: Theme.easeOut }
        NumberAnimation { target: windowText; property: "opacity"; to: 1; duration: Theme.durFast; easing.type: Theme.easeOut }
    }

    onActiveWindowChanged: {
        stolenIndex = -1;
        titleChange.restart();
    }
}
