pragma ComponentBehavior: Bound

import QtQuick
import "../styles"

Item {
    id: fx

    property font font
    property real leftPadding: 10
    property int maxTitleWidth: 420
    property real viewportWidth: 448
    readonly property bool reduceMotion: Theme.reduceMotion

    property bool animating: false
    property string restTitle: ""

    property real widthFrom: 0
    property real widthTo: 0
    property real currentWidth: 0
    property real widthElapsed: 0
    property real widthDuration: 0

    readonly property int restTitleWidth: restTitle.length
        ? Math.min(maxTitleWidth, Math.ceil(leftPadding + restMetrics.advanceWidth))
        : 0
    readonly property vector2d padding: Qt.vector2d(24, 12)
    readonly property vector2d fieldSize: Qt.vector2d(Math.ceil(viewportWidth) + 2 * padding.x, height + 2 * padding.y)
    readonly property real maxRadiusPx: 16.4 * Theme.titleLensBlur
    readonly property bool effectsActive: compositor.active && compositor.status === Loader.Ready

    implicitWidth: Math.round(currentWidth)
    implicitHeight: 30

    onReduceMotionChanged: {
        if (reduceMotion && animating)
            setImmediate(restTitle)
    }

    function ease(t: real): real {
        return t * t * (3 - 2 * t)
    }

    function clearSlots(): void {
        const list = [slot0, slot1, slot2, slot3]
        for (let i = 0; i < list.length; ++i) {
            list[i].active = false
            list[i].incoming = false
            list[i].soloGather = false
            list[i].spread = 1
            list[i].spreadFrom = 1
            list[i].elapsed = 0
            list[i].title = ""
        }
    }

    function setImmediate(title: string): void {
        animating = false
        clearSlots()
        restTitle = title
        if (title.length > 0) {
            slot0.title = title
            slot0.spread = 0
            slot0.spreadFrom = 0
            slot0.active = true
        }
        currentWidth = restTitleWidth
        widthFrom = currentWidth
        widthTo = currentWidth
        widthElapsed = 0
        widthDuration = 0
    }

    function pickSlot(title: string): Slot {
        const list = [slot0, slot1, slot2, slot3]
        // Reuse an active outgoing slot when switching straight back to the same title.
        for (let i = 0; i < list.length; ++i) {
            if (list[i].active && list[i].title === title)
                return list[i]
        }
        for (let i = 0; i < list.length; ++i) {
            if (!list[i].active)
                return list[i]
        }
        let faintest = list[0]
        for (let i = 1; i < list.length; ++i) {
            if (list[i].spread > faintest.spread)
                faintest = list[i]
        }
        return faintest
    }

    function switchTitle(title: string): void {
        if (title === restTitle)
            return
        const dur = Math.max(1, Theme.titleLensDuration)
        const list = [slot0, slot1, slot2, slot3]

        if (!animating) {
            const oldTitle = restTitle
            restTitle = title

            clearSlots()

            if (oldTitle.length > 0) {
                slot0.title = oldTitle
                slot0.incoming = false
                slot0.soloGather = false
                slot0.spreadFrom = 0
                slot0.spread = 0
                slot0.elapsed = 0
                slot0.duration = dur
                slot0.active = true
            }

            if (title.length > 0) {
                slot1.title = title
                slot1.incoming = true
                slot1.soloGather = oldTitle.length === 0
                slot1.spreadFrom = 1
                slot1.spread = 1
                slot1.elapsed = 0
                slot1.duration = dur
                slot1.active = true
            }

            widthFrom = currentWidth
            widthTo = restTitleWidth
            widthElapsed = 0
            widthDuration = dur
            animating = true
            return
        }

        // Reverse any gathering slot from its current spread on mid-transition interruption.
        for (let i = 0; i < list.length; ++i) {
            const s = list[i]
            if (s.active && s.incoming) {
                if (s.spread >= 0.996 || s.title.length === 0) {
                    s.active = false
                    s.incoming = false
                } else {
                    s.incoming = false
                    s.spreadFrom = s.spread
                    s.elapsed = 0
                    s.duration = Math.max(1, dur * Math.max(0.35, 1 - s.spread))
                }
            }
        }

        let anyOutgoing = false
        for (let i = 0; i < list.length; ++i) {
            if (list[i].active)
                anyOutgoing = true
        }

        restTitle = title

        if (title.length > 0) {
            const target = pickSlot(title)
            const reusing = target.active && target.title === title
            target.title = title
            target.incoming = true
            target.soloGather = !anyOutgoing
            target.spreadFrom = reusing ? target.spread : 1
            target.spread = target.spreadFrom
            target.elapsed = 0
            target.duration = reusing ? Math.max(1, dur * Math.max(0.35, target.spreadFrom)) : dur
            target.active = true
        }

        widthFrom = currentWidth
        widthTo = restTitleWidth
        widthElapsed = 0
        widthDuration = dur

        let anyActive = widthFrom !== widthTo
        for (let i = 0; i < list.length; ++i) {
            if (list[i].active)
                anyActive = true
        }
        animating = anyActive
    }

    function advance(dt: real): void {
        const list = [slot0, slot1, slot2, slot3]
        while (dt > 0 && animating) {
            let maxRem = Math.max(0, widthDuration - widthElapsed)
            for (let i = 0; i < list.length; ++i) {
                if (list[i].active)
                    maxRem = Math.max(maxRem, Math.max(0, list[i].duration - list[i].elapsed))
            }

            const step = maxRem > 0 ? Math.min(dt, maxRem) : dt
            dt -= step

            if (widthElapsed < widthDuration) {
                widthElapsed = Math.min(widthDuration, widthElapsed + step)
                const wp = widthDuration > 0 ? widthElapsed / widthDuration : 1
                currentWidth = widthFrom + (widthTo - widthFrom) * ease(wp)
            } else {
                currentWidth = widthTo
            }

            let stillRunning = widthElapsed < widthDuration
            for (let i = 0; i < list.length; ++i) {
                const s = list[i]
                if (!s.active)
                    continue
                s.elapsed = Math.min(s.duration, s.elapsed + step)
                const u = s.duration > 0 ? s.elapsed / s.duration : 1
                if (s.incoming) {
                    const shaped = (s.soloGather || s.spreadFrom < 0.999) ? u : Math.pow(u, 1.48)
                    const p = Math.sin(shaped * Math.PI * 0.5)
                    s.spread = s.spreadFrom * (1 - p)
                    if (s.elapsed < s.duration)
                        stillRunning = true
                } else {
                    const shaped = s.spreadFrom > 0.001 ? u : Math.pow(u, 0.82)
                    const p = Math.sin(shaped * Math.PI * 0.5)
                    s.spread = s.spreadFrom + (1 - s.spreadFrom) * p
                    if (s.elapsed >= s.duration) {
                        s.active = false
                        s.spread = 1
                    } else {
                        stillRunning = true
                    }
                }
            }

            if (!stillRunning) {
                currentWidth = widthTo
                for (let i = 0; i < list.length; ++i) {
                    if (list[i].active && list[i].incoming)
                        list[i].spread = 0
                    else
                        list[i].active = false
                }
                animating = false
            }
        }
    }

    FrameAnimation {
        running: fx.animating && !fx.reduceMotion
        onTriggered: fx.advance(Math.min(frameTime, 0.05) * 1000)
    }

    TextMetrics {
        id: restMetrics
        font: fx.font
        text: fx.restTitle
    }

    component CaptureText: Text {
        height: fx.height
        font: fx.font
        leftPadding: fx.leftPadding
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        renderType: Text.CurveRendering
        color: Theme.fg0
    }

    component Slot: Item {
        id: slot
        property string title: ""
        property bool active: false
        property bool incoming: false
        property bool soloGather: false
        property real elapsed: 0
        property real duration: 195
        property real spreadFrom: 1
        property real spread: 1

        readonly property int titleWidth: title.length
            ? Math.min(fx.maxTitleWidth, Math.ceil(fx.leftPadding + slotMetrics.advanceWidth))
            : 0
        readonly property real visibleRight: Math.min(fx.viewportWidth, titleWidth)
        readonly property real centerX: title.length
            ? 0.5 * (fx.leftPadding + Math.max(fx.leftPadding, visibleRight))
            : 0.5 * fx.viewportWidth
        readonly property real halfSpan: title.length
            ? Math.max(18, 0.5 * (visibleRight - fx.leftPadding))
            : 36
        readonly property real alpha: active && title.length > 0
            ? Math.pow(Math.max(0, 1 - spread), 1.55)
            : 0
        readonly property vector4d geo: Qt.vector4d(spread, alpha, centerX, halfSpan)

        TextMetrics {
            id: slotMetrics
            font: fx.font
            text: slot.title
        }
    }

    Slot { id: slot0 }
    Slot { id: slot1 }
    Slot { id: slot2 }
    Slot { id: slot3 }

    Loader {
        id: compositor
        width: fx.viewportWidth
        height: fx.height
        active: fx.animating

        sourceComponent: Item {
            anchors.fill: parent

            CaptureText {
                id: cap0
                width: slot0.titleWidth
                text: slot0.title
            }
            CaptureText {
                id: cap1
                width: slot1.titleWidth
                text: slot1.title
            }
            CaptureText {
                id: cap2
                width: slot2.titleWidth
                text: slot2.title
            }
            CaptureText {
                id: cap3
                width: slot3.titleWidth
                text: slot3.title
            }

            ShaderEffect {
                anchors.fill: parent
                fragmentShader: "title-lens.frag.qsb"

                readonly property real maxRadius: fx.maxRadiusPx
                readonly property real glowStrength: Theme.titleLensGlow
                readonly property vector2d fieldSize: fx.fieldSize
                readonly property vector2d padding: fx.padding
                readonly property color plainColor: Theme.fg0
                readonly property vector4d geo0: slot0.geo
                readonly property vector4d geo1: slot1.geo
                readonly property vector4d geo2: slot2.geo
                readonly property vector4d geo3: slot3.geo

                // Omit textureSize so ShaderEffectSource scales sourceRect by devicePixelRatio.
                readonly property ShaderEffectSource tex0: ShaderEffectSource {
                    sourceItem: cap0
                    sourceRect: Qt.rect(-fx.padding.x, -fx.padding.y, fx.fieldSize.x, fx.fieldSize.y)
                    hideSource: true
                    visible: false
                }
                readonly property ShaderEffectSource tex1: ShaderEffectSource {
                    sourceItem: cap1
                    sourceRect: Qt.rect(-fx.padding.x, -fx.padding.y, fx.fieldSize.x, fx.fieldSize.y)
                    hideSource: true
                    visible: false
                }
                readonly property ShaderEffectSource tex2: ShaderEffectSource {
                    sourceItem: cap2
                    sourceRect: Qt.rect(-fx.padding.x, -fx.padding.y, fx.fieldSize.x, fx.fieldSize.y)
                    hideSource: true
                    visible: false
                }
                readonly property ShaderEffectSource tex3: ShaderEffectSource {
                    sourceItem: cap3
                    sourceRect: Qt.rect(-fx.padding.x, -fx.padding.y, fx.fieldSize.x, fx.fieldSize.y)
                    hideSource: true
                    visible: false
                }
            }
        }
    }
}
