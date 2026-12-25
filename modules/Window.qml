pragma ComponentBehavior: Bound

import QtQuick
import "../styles"

Text {
    id: windowText

    font.family: Theme.fontFamily
    font.pixelSize: 16
    font.letterSpacing: -0.5
    // Hide only native glyphs during transitions so child items stay visible and metrics stay intact.
    color: lens.effectsActive ? "transparent" : Theme.fg0

    property string activeWindow: ""
    property int stolenIndex: -1
    property bool primed: false

    function letterToSteal(last = false): var {
        const visibleText = lineMetrics.elidedText
        let index = visibleText.length - 1
        while (index >= 0 && visibleText[index].toLowerCase() === visibleText[index].toUpperCase())
            index--
        if (index < 0 || activeWindow[index] !== visibleText[index])
            return null
        if (!last && index > 0 && visibleText[index - 1].toLowerCase() !== visibleText[index - 1].toUpperCase())
            index--
        return { glyph: visibleText[index], index }
    }

    height: 30
    width: lens.implicitWidth
    verticalAlignment: Text.AlignVCenter
    leftPadding: 10
    elide: Text.ElideRight
    textFormat: Text.PlainText
    renderType: Text.CurveRendering
    text: stolenIndex >= 0 && stolenIndex < activeWindow.length
        ? activeWindow.slice(0, stolenIndex) + " " + activeWindow.slice(stolenIndex + 1)
        : activeWindow

    Component.onCompleted: {
        if (activeWindow.length > 0 && !primed) {
            primed = true
            lens.setImmediate(activeWindow)
        }
    }

    onActiveWindowChanged: {
        stolenIndex = -1
        // NiriService arrives asynchronously after startup; snap the first non-empty title once.
        if (!primed || Theme.reduceMotion) {
            primed = primed || activeWindow.length > 0
            lens.setImmediate(activeWindow)
            return
        }
        lens.switchTitle(activeWindow)
    }

    TextMetrics {
        id: lineMetrics
        font: windowText.font
        text: windowText.activeWindow
        elide: Qt.ElideRight
        elideWidth: Math.max(0, lens.restTitleWidth - windowText.leftPadding)
    }

    TitleLens {
        id: lens
        height: windowText.height
        font: windowText.font
        leftPadding: windowText.leftPadding
        maxTitleWidth: 420
        viewportWidth: 448
    }
}
