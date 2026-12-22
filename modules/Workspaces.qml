pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "../styles"

Item {
    id: ribbon

    property list<string> daemonCommand: [Quickshell.shellDir + "/niri-workspaces-rs/target/release/niri-workspaces"]
    property int restartDelay: 1000

    height: 30
    width: layoutWidth.value

    property bool reduceMotion: Theme.reduceMotion
    property bool awaitingSnapshot: true
    property bool moving: false
    property bool roundingInPlace: false
    property bool roundUntilArrival: false
    property bool leadingRight: true
    property bool animateColor: false
    property color fromColor: "#888888"
    property var layout: ({
        groups: { byKey: new Map(), values: [] },
        windows: { byKey: new Map(), values: [] },
        focus: null, width: 2 * inset, remembered: new Map()
    })

    readonly property Stroke block: focusBlock
    readonly property real inset: 10
    readonly property real cellWidth: 7        // pitch of windows inside a workspace
    readonly property real workspaceGap: 9.344
    readonly property real thinWidth: 2
    readonly property real blockWidth: 5
    readonly property real blockHeight: 18
    readonly property real dotSize: 3
    readonly property bool empty: layout.focus?.empty ?? false
    readonly property string number: layout.focus?.number ?? ""
    readonly property color goalColor: layout.focus?.color ?? "#888888"
    readonly property real leftScreenX: goal.value + leftEdge.value
    readonly property real rightScreenX: goal.value + rightEdge.value
    readonly property real leftScreenVelocity: goal.velocity + leftEdge.velocity
    readonly property real rightScreenVelocity: goal.velocity + rightEdge.velocity
    readonly property bool focusMoving: !roundingInPlace && (leftEdge.moving || rightEdge.moving || goal.moving)
    readonly property real roundness: Math.max(0, Math.min(rounding.value, 1))
    readonly property real leadStiffness: Theme.workspaceFocusStiffness * (1 + Theme.workspaceFocusStretch)
    readonly property real trailStiffness: Theme.workspaceFocusStiffness / (1 + Theme.workspaceFocusStretch)
    readonly property list<Spring> springs: [
        layoutWidth, goal, leftEdge, rightEdge, emptyReveal, rounding, colorProgress, glowLevel, numberReveal
    ]

    FontMetrics {
        id: metrics
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    Process {
        id: daemon

        command: ribbon.daemonCommand
        running: command.length > 0
        // A failed exec can change running without emitting exited.
        onRunningChanged: {
            if (!running && ribbon.daemonCommand.length > 0) {
                ribbon.awaitingSnapshot = true
                restartTimer.interval = ribbon.restartDelay
                restartTimer.restart()
                ribbon.restartDelay = Math.min(ribbon.restartDelay * 2, 10000)
            }
        }
        stdout: SplitParser {
            onRead: line => {
                if (ribbon.applyStatus(line))
                    ribbon.restartDelay = 1000
            }
        }
    }

    Timer {
        id: restartTimer
        onTriggered: daemon.running = ribbon.daemonCommand.length > 0
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: mouse.containsMouse ? Theme.hoverBg : "transparent"

        Behavior on color {
            ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut }
        }
    }

    MouseArea {
        id: mouse
        z: 1
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }

    component AppearanceSpring: Spring { positionEpsilon: 0.0001 }

    component Stroke: Shape {
        id: stroke

        required property color color
        property real radius: 0
        property real gap: 0
        property real inkHeight: height
        readonly property real inkTop: (height - inkHeight) / 2
        readonly property real segmentHeight: gap > 0 ? (inkHeight - gap) / 2 : inkHeight

        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            strokeWidth: -1
            fillColor: stroke.color
            fillRule: ShapePath.WindingFill
            // Both halves use the same centered raster surface.
            PathRectangle {
                y: stroke.inkTop
                width: stroke.width
                height: stroke.segmentHeight
                radius: stroke.radius
            }
            PathRectangle {
                y: (stroke.height + stroke.gap) / 2
                width: stroke.width
                height: stroke.gap > 0 ? stroke.segmentHeight : 0
            }
        }
    }

    component Absorbed: Item {
        id: visual

        required property real centerX
        required property real laneWidth
        required property real naturalWidth
        required property real naturalHeight
        required property bool latchWhenAbsorbed
        property bool focusTarget: false
        property real fadeDistance: ribbon.cellWidth / 2
        property real reveal: 1
        property alias release: releaseSpring

        readonly property real leftGap: ribbon.layout.focus ? ribbon.block.x - centerX : -fadeDistance
        readonly property real rightGap: ribbon.layout.focus ? centerX - (ribbon.block.x + ribbon.block.width) : fadeDistance
        readonly property real gap: Math.max(0, leftGap, rightGap)
        readonly property real presence: ribbon.smoothstep(gap / fadeDistance)
        readonly property real sizeFactor: Math.min(presence * reveal * releaseSpring.value,
            laneWidth / Math.max(naturalWidth, 0.001), 1.4 * gap / Math.max(naturalWidth, 0.001))
        readonly property real pull: Math.min(0.25 * gap, 1.25 * (1 - presence), Math.max(0, (laneWidth - width) / 2))

        width: naturalWidth * sizeFactor
        height: naturalHeight * sizeFactor
        x: centerX - width / 2 + (leftGap > 0 ? pull : -pull)
        y: (ribbon.height - height) / 2
        visible: width > 0 && height > 0

        AppearanceSpring { id: releaseSpring; value: 1; target: 1 }

        function settleAbsorption(): void {
            releaseSpring.target = focusTarget || (latchWhenAbsorbed && presence === 0) ? 0 : 1
            releaseSpring.settle()
        }

        function updateAbsorption(dt: real, crossedGoal: bool): void {
            if (latchWhenAbsorbed && (presence === 0 || (focusTarget && crossedGoal))) {
                releaseSpring.target = 0
                releaseSpring.settle()
            } else if (!latchWhenAbsorbed) {
                releaseSpring.target = 1
            }
            releaseSpring.advance(dt)
        }
    }

    function readLayout(line: string): var {
        const rows = JSON.parse(line).workspaces
        if (!Array.isArray(rows))
            throw new Error("expected a workspaces array")

        const groups = []
        const windows = []
        const groupIds = new Set()
        const windowIds = new Set()
        const remembered = new Map()
        const idPattern = /^(0|[1-9][0-9]*)$/
        let focus = null
        let x = inset

        for (const row of rows) {
            if (typeof row.id !== "string" || !idPattern.test(row.id) || groupIds.has(row.id)
                    || !Number.isInteger(row.idx) || row.idx < 0 || row.idx > 255
                    || typeof row.name !== "string"
                    || typeof row.focused !== "boolean" || !Array.isArray(row.windows)
                    || (row.active_window_id !== null && (typeof row.active_window_id !== "string"
                        || !idPattern.test(row.active_window_id))) || (row.focused && focus))
                throw new Error("invalid workspace")
            groupIds.add(row.id)

            const active = row.windows.find(window => window.id === row.active_window_id)
                ?? row.windows.find(window => window.id === layout.remembered.get(row.id))
                ?? row.windows[0]
            if (active)
                remembered.set(row.id, active.id)

            const nameWidth = row.focused && active && row.name ? metrics.advanceWidth(row.name + " ") : 0
            let letterX = 0
            const letters = Array.from(row.name, (text, index) => {
                const width = metrics.advanceWidth(text)
                const letter = { key: index, text, x: letterX, width }
                letterX += width
                return letter
            })
            const groupKey = row.id
            const oldGroup = layout.groups.byKey.get(groupKey)?.entry
            const letterModel = keyedModel(letters, oldGroup?.letters,
                () => ribbon.layout.groups.byKey.get(groupKey)?.entry.letters.byKey)
            const marksX = x + nameWidth
            const number = row.windows.length === 0 && row.idx > 4 ? String(row.idx) : ""
            const marksWidth = row.windows.length ? row.windows.length * cellWidth
                : Math.max(cellWidth, metrics.advanceWidth(number))
            const dotCenter = alignedCenter(marksX + marksWidth / 2, dotSize)

            groups.push({ key: row.id, x, nameWidth, letters: letterModel, dotCenter, marksWidth, number,
                empty: row.windows.length === 0, focused: row.focused })
            if (row.focused && !active)
                focus = { key: "workspace:" + row.id, x: dotCenter, color: "#888888", empty: true, number }

            row.windows.forEach((window, index) => {
                if (typeof window.id !== "string" || !idPattern.test(window.id) || windowIds.has(window.id)
                        || typeof window.color !== "string" || !/^#[\da-f]{6}$/i.test(window.color)
                        || typeof window.tmux !== "boolean")
                    throw new Error("invalid window")
                windowIds.add(window.id)
                const center = marksX + (index + 0.5) * cellWidth
                const position = alignedCenter(center, blockWidth)
                const selected = window === active
                const target = row.focused && selected
                windows.push({ key: window.id, position, thinPosition: alignedCenter(center, thinWidth),
                    color: window.color, tmux: window.tmux, focused: row.focused, selected, target })
                if (target)
                    focus = { key: "window:" + window.id, x: position, color: window.color, empty: false, number: "" }
            })
            x = marksX + marksWidth + workspaceGap
        }
        return {
            groups: keyedModel(groups, layout.groups, () => ribbon.layout.groups.byKey),
            windows: keyedModel(windows, layout.windows, () => ribbon.layout.windows.byKey),
            focus, remembered, width: rows.length ? x - workspaceGap + inset : 2 * inset
        }
    }

    function keyedModel(entries: var, previous: var, current: var): var {
        const byKey = new Map()
        const values = entries.map(entry => {
            const key = entry.key
            // ScriptModel matches object identity. The stable row reads its
            // data from the snapshot so a geometry change keeps the delegate.
            const row = previous?.byKey.get(key)?.row ?? {
                key,
                get data() { return current()?.get(key)?.entry ?? entry }
            }
            byKey.set(key, { row, entry })
            return row
        })
        return { values, byKey }
    }

    function alignedCenter(center: real, strokeWidth: real): real {
        return Math.round(center - strokeWidth / 2) + strokeWidth / 2
    }

    function applyStatus(line: string): bool {
        let next
        try {
            next = readLayout(line)
        } catch (error) {
            console.warn("Workspaces: invalid status:", error)
            return false
        }

        const previous = layout.focus
        const changedTarget = next.focus?.key !== previous?.key
        const snap = awaitingSnapshot || reduceMotion
        const center = (leftScreenX + rightScreenX) / 2
        const oldGoal = goal.value
        const oldVelocity = goal.velocity
        const oldColor = focusBlock.color
        animateColor = reduceMotion && !awaitingSnapshot
        if (changedTarget) {
            const nextEmpty = next.focus?.empty ?? false
            roundUntilArrival = !nextEmpty && !roundingInPlace
                && (roundUntilArrival || (empty && emptyReveal.value > 0))
            roundingInPlace = nextEmpty && !empty && !moving
            // The number and the point occupy the same position.
            numberReveal.value = 0
            numberReveal.velocity = 0
        }

        // Commit models, geometry targets and focus in the same event turn.
        layout = next
        if (snap) {
            settle()
        } else {
            if (!previous || !next.focus) {
                if (next.focus) {
                    const anchor = targetAnchor()
                    goal.value = anchor.value
                    goal.velocity = anchor.velocity
                } else {
                    goal.settle()
                }
                leftEdge.settle()
                rightEdge.settle()
                emptyReveal.settle()
                roundingInPlace = false
                rounding.settle()
                colorProgress.settle()
            } else if (changedTarget) {
                const anchor = targetAnchor()
                goal.value = anchor.value
                goal.velocity = anchor.velocity
                // Rebase the edge springs without changing screen position or velocity.
                leftEdge.value += oldGoal - goal.value
                rightEdge.value += oldGoal - goal.value
                leftEdge.velocity += oldVelocity - goal.velocity
                rightEdge.velocity += oldVelocity - goal.velocity
                if (goal.target !== center)
                    leadingRight = goal.target > center
            }
            if (previous && next.focus && previous.color !== next.focus.color) {
                fromColor = oldColor
                colorProgress.value = 0
                colorProgress.velocity = 0
            }
            if (!roundingInPlace)
                updateVisuals(0, false)
            updateMoving()
        }
        awaitingSnapshot = false
        return true
    }

    function targetAnchor(): Spring {
        for (let i = 0; i < windowItems.count; ++i) {
            const item = windowItems.itemAt(i)
            if (item.focusTarget)
                return item.anchor
        }
        for (let i = 0; i < groupItems.count; ++i) {
            const item = groupItems.itemAt(i)
            if (item.entry.focused)
                return item.dotAnchor
        }
        return goal
    }

    function settle(): void {
        roundingInPlace = false
        roundUntilArrival = false
        for (const spring of springs)
            spring.settle()
        for (let i = 0; i < groupItems.count; ++i)
            groupItems.itemAt(i).settle()
        for (let i = 0; i < windowItems.count; ++i)
            windowItems.itemAt(i).settle()
        moving = false
    }

    onReduceMotionChanged: {
        animateColor = false
        if (reduceMotion && !awaitingSnapshot)
            settle()
    }

    function updateVisuals(dt: real, crossedGoal: bool): void {
        for (let i = 0; i < groupItems.count; ++i)
            groupItems.itemAt(i).updateAbsorption(dt, crossedGoal)
        for (let i = 0; i < windowItems.count; ++i) {
            const mark = windowItems.itemAt(i)
            mark.updateAbsorption(dt, crossedGoal)
            if (dt === 0 || mark.absorbed)
                mark.updateStyle(0, false)
        }
    }

    function updateMoving(): void {
        moving = roundingInPlace || springs.some(spring => spring.moving)
        for (let i = 0; !moving && i < groupItems.count; ++i)
            moving = groupItems.itemAt(i).moving
        for (let i = 0; !moving && i < windowItems.count; ++i)
            moving = windowItems.itemAt(i).moving
    }

    function advance(dt: real): void {
        if (roundingInPlace) {
            // Keep the source pose and layout still until the capsule has rounded.
            rounding.advance(dt)
            if (roundness >= 0.85)
                roundingInPlace = false
            return
        }

        const separation = focusBlock.midX - goal.value
        for (let i = 0; i < windowItems.count; ++i)
            windowItems.itemAt(i).updateStyle(dt, false)
        for (const spring of springs)
            spring.advance(dt)
        for (let i = 0; i < groupItems.count; ++i)
            groupItems.itemAt(i).advanceLayout(dt)
        for (let i = 0; i < windowItems.count; ++i)
            windowItems.itemAt(i).advanceLayout(dt)

        const remaining = focusBlock.midX - goal.value
        if (roundUntilArrival && (!focusMoving
                || (emptyReveal.value <= 0.15 && Math.abs(remaining) <= focusBlock.width / 2)))
            roundUntilArrival = false
        updateVisuals(dt, separation * remaining <= 0)
        updateMoving()
    }

    FrameAnimation {
        running: ribbon.moving && !ribbon.reduceMotion
        onTriggered: {
            // Sample fast absorption between rendered frames.
            const elapsed = Math.min(frameTime, 0.05)
            const steps = Math.ceil(elapsed / 0.005)
            for (let step = 0; step < steps && ribbon.moving; ++step)
                ribbon.advance(elapsed / steps)
        }
    }

    function dimColor(base: color): color {
        return Qt.rgba((Math.floor(Math.round(base.r * 255) * 0.6) + 30) / 255,
                       (Math.floor(Math.round(base.g * 255) * 0.6) + 30) / 255,
                       (Math.floor(Math.round(base.b * 255) * 0.6) + 30) / 255, 1)
    }

    function blend(from: color, to: color, amount: real): color {
        return Qt.rgba(from.r + (to.r - from.r) * amount,
                       from.g + (to.g - from.g) * amount,
                       from.b + (to.b - from.b) * amount, 1)
    }

    function smoothstep(t: real): real {
        t = Math.max(0, Math.min(t, 1))
        return t * t * (3 - 2 * t)
    }

    // Match the incoming slope where compression starts.
    function softenLimit(value: real, limit: real, shoulder: real): real {
        const excess = value - (limit - shoulder)
        return excess <= 0 ? value : limit - shoulder * shoulder / (shoulder + excess)
    }

    Spring { id: layoutWidth; target: ribbon.layout.width; value: 2 * ribbon.inset }
    Spring { id: goal; target: ribbon.layout.focus?.x ?? ribbon.inset }
    Spring {
        id: leftEdge
        target: -ribbon.blockWidth / 2
        stiffness: ribbon.leadingRight ? ribbon.trailStiffness : ribbon.leadStiffness
        dampingRatio: Theme.workspaceFocusDamping
    }
    Spring {
        id: rightEdge
        target: ribbon.blockWidth / 2
        stiffness: ribbon.leadingRight ? ribbon.leadStiffness : ribbon.trailStiffness
        dampingRatio: Theme.workspaceFocusDamping
    }
    AppearanceSpring { id: emptyReveal; target: ribbon.empty ? 1 : 0 }
    AppearanceSpring { id: rounding; stiffness: 2300; target: ribbon.empty || ribbon.roundUntilArrival ? 1 : 0 }
    AppearanceSpring { id: colorProgress; stiffness: 1600; value: 1; target: 1 }
    AppearanceSpring {
        id: glowLevel
        stiffness: 16000
        target: ribbon.reduceMotion || Theme.workspaceFocusGlow === 0 ? 0 : -Math.expm1(
            -(Math.abs(ribbon.leftScreenVelocity) + Math.abs(ribbon.rightScreenVelocity)) / 760)
    }
    AppearanceSpring {
        id: numberReveal
        target: ribbon.number && !ribbon.focusMoving && !ribbon.roundingInPlace && !emptyReveal.moving ? 1 : 0
    }

    Repeater {
        id: groupItems
        model: ScriptModel {
            objectProp: "key"
            comparisonMode: ObjectComparison.Identity
            values: ribbon.layout.groups.values
        }

        Item {
            id: group

            required property var modelData
            readonly property var entry: modelData.data
            readonly property alias dotAnchor: dotPosition
            readonly property bool moving: groupPosition.moving || nameWidth.moving || dotPosition.moving
                || dot.release.moving || lettersMoving()

            Spring { id: groupPosition; target: group.entry.x }
            Spring { id: nameWidth; target: group.entry.nameWidth }
            Spring {
                id: dotPosition
                target: group.entry.dotCenter
            }

            Component.onCompleted: {
                groupPosition.settle()
                if (ribbon.awaitingSnapshot || ribbon.reduceMotion) {
                    nameWidth.settle()
                    dotPosition.settle()
                } else {
                    dotPosition.value = ribbon.alignedCenter(groupPosition.value, ribbon.dotSize)
                }
            }

            function lettersMoving(): bool {
                for (let i = 0; i < letters.count; ++i) {
                    if (letters.itemAt(i).release.moving)
                        return true
                }
                return false
            }

            function settle(): void {
                groupPosition.settle()
                nameWidth.settle()
                dotPosition.settle()
                dot.settleAbsorption()
                for (let i = 0; i < letters.count; ++i)
                    letters.itemAt(i).settleAbsorption()
            }

            function advanceLayout(dt: real): void {
                groupPosition.advance(dt)
                nameWidth.advance(dt)
                dotPosition.advance(dt)
            }

            function updateAbsorption(dt: real, crossedGoal: bool): void {
                dot.updateAbsorption(dt, crossedGoal)
                for (let i = 0; i < letters.count; ++i)
                    letters.itemAt(i).updateAbsorption(dt, false)
            }

            Repeater {
                id: letters
                model: ScriptModel {
                    objectProp: "key"
                    comparisonMode: ObjectComparison.Identity
                    values: group.entry.letters.values
                }

                Absorbed {
                    id: letter

                    required property var modelData
                    readonly property var entry: modelData.data
                    centerX: groupPosition.value + entry.x + laneWidth / 2
                    laneWidth: Math.max(0, Math.min(naturalWidth, nameWidth.value - entry.x))
                    naturalWidth: entry.width
                    naturalHeight: glyph.implicitHeight
                    latchWhenAbsorbed: group.entry.nameWidth === 0
                    reveal: naturalWidth > 0 ? ribbon.smoothstep(laneWidth / naturalWidth) : 0
                    opacity: presence * reveal * release.value
                    clip: true

                    Text {
                        id: glyph
                        text: letter.entry.text
                        textFormat: Text.PlainText
                        font: metrics.font
                        color: "#cccccc"
                        anchors.centerIn: parent
                        scale: letter.sizeFactor
                    }
                }
            }

            Absorbed {
                id: dot

                centerX: dotPosition.value
                laneWidth: group.entry.marksWidth
                naturalWidth: ribbon.dotSize
                naturalHeight: ribbon.dotSize
                y: (ribbon.height - height) / 2 + 0.5
                focusTarget: group.entry.empty && group.entry.focused
                latchWhenAbsorbed: focusTarget
                reveal: group.entry.empty && !group.entry.number ? emptyReveal.value : 0

                Stroke {
                    anchors.fill: parent
                    radius: width / 2
                    color: "#888888"
                }
            }
        }
    }

    Repeater {
        id: windowItems
        model: ScriptModel {
            objectProp: "key"
            comparisonMode: ObjectComparison.Identity
            values: ribbon.layout.windows.values
        }

        Absorbed {
            id: mark

            required property var modelData
            readonly property var entry: modelData.data
            readonly property alias anchor: position
            readonly property bool absorbed: presence === 0 || release.value === 0
            readonly property bool held: focusTarget && ribbon.focusMoving
            readonly property real restThickness: !entry.focused && entry.selected ? 1 : 0
            readonly property real restBrightness: entry.focused ? 1 : 0
            readonly property real strokeGap: entry.tmux ? 4 * (1 - thickness.value) * sizeFactor : 0
            readonly property bool moving: position.moving || thinPosition.moving || growth.moving
                || release.moving || (!held && (thickness.moving || brightness.moving))
            property color baseColor: entry.color

            centerX: thinPosition.value + (position.value - thinPosition.value) * thickness.value
            laneWidth: Math.max(ribbon.cellWidth, naturalWidth)
            naturalWidth: ribbon.thinWidth + (ribbon.blockWidth - ribbon.thinWidth) * thickness.value
            naturalHeight: 14 + 4 * thickness.value
            focusTarget: entry.target
            latchWhenAbsorbed: focusTarget
            fadeDistance: Math.max(1, Math.floor(ribbon.cellWidth / 2))
            reveal: growth.value
            // Keep the antialiased edge clear in the last subpixel before absorption.
            opacity: presence * ribbon.smoothstep((gap - pull - width / 2) / 0.8)

            Spring { id: position; target: mark.entry.position }
            Spring { id: thinPosition; target: mark.entry.thinPosition }
            AppearanceSpring { id: growth; target: 1 }
            AppearanceSpring { id: thickness }
            AppearanceSpring { id: brightness }

            Behavior on baseColor {
                enabled: !ribbon.awaitingSnapshot && !ribbon.reduceMotion
                ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut }
            }

            Component.onCompleted: {
                position.settle()
                thinPosition.settle()
                updateStyle(0, true)
            }

            function settle(): void {
                position.settle()
                thinPosition.settle()
                growth.settle()
                settleAbsorption()
                updateStyle(0, true)
            }

            function advanceLayout(dt: real): void {
                position.advance(dt)
                thinPosition.advance(dt)
                growth.advance(dt)
            }

            function updateStyle(dt: real, snap: bool): void {
                if (!snap && held && !absorbed) {
                    thickness.velocity = 0
                    brightness.velocity = 0
                    return
                }
                thickness.target = restThickness
                brightness.target = restBrightness
                if (snap || absorbed) {
                    thickness.settle()
                    brightness.settle()
                } else {
                    thickness.advance(dt)
                    brightness.advance(dt)
                }
            }

            Stroke {
                y: -mark.y
                width: mark.width
                height: ribbon.height
                inkHeight: mark.height
                gap: mark.strokeGap
                color: ribbon.reduceMotion
                    ? (mark.entry.focused ? mark.entry.color : ribbon.dimColor(mark.entry.color))
                    : ribbon.blend(ribbon.dimColor(mark.baseColor), mark.baseColor, brightness.value)

                Behavior on color {
                    enabled: ribbon.animateColor
                    ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut }
                }
            }
        }
    }

    RectangularShadow {
        z: -1
        x: focusBlock.x
        y: focusBlock.y
        width: focusBlock.width
        height: focusBlock.height
        color: focusBlock.color
        radius: focusBlock.radius
        antialiasing: false
        blur: 1.7 + 1.9 * glowLevel.value
        spread: (0.95 + 0.25 * Theme.workspaceFocusGlow) * glowLevel.value
        opacity: ribbon.focusMoving && !ribbon.reduceMotion && ribbon.layout.focus
            ? 0.88 * -Math.expm1(-Theme.workspaceFocusGlow / 0.3) * glowLevel.value : 0
        visible: opacity > 0
    }

    Stroke {
        id: focusBlock

        readonly property real dot: emptyReveal.value
        readonly property real edgeCenter: (ribbon.leftScreenX + ribbon.rightScreenX) / 2
        readonly property real normalWidth: ribbon.softenLimit(
            Math.max(ribbon.blockWidth * Theme.workspaceFocusMinWidth, rightEdge.value - leftEdge.value),
            ribbon.width - 2, ribbon.blockWidth)
        readonly property real midX: {
            const halfStrip = ribbon.width / 2
            const room = halfStrip - 1 - normalWidth / 2
            const offset = edgeCenter - halfStrip
            return halfStrip + Math.sign(offset) * ribbon.softenLimit(Math.abs(offset), room, Math.min(8, room))
        }

        width: normalWidth + (ribbon.dotSize - normalWidth) * dot
        height: ribbon.blockHeight + (ribbon.dotSize - ribbon.blockHeight) * dot
        x: midX - width / 2
        y: (ribbon.height - height) / 2 + dot * 0.5
        radius: ribbon.roundness * Math.min(width, height) / 2
        color: ribbon.reduceMotion ? ribbon.goalColor : ribbon.blend(ribbon.fromColor, ribbon.goalColor, colorProgress.value)
        opacity: 1 - ribbon.smoothstep(2 * numberReveal.value)
        visible: ribbon.layout.focus !== null && opacity > 0

        Behavior on color {
            enabled: ribbon.animateColor
            ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut }
        }
    }

    Text {
        text: ribbon.number
        textFormat: Text.PlainText
        font: metrics.font
        color: "#888888"
        x: focusBlock.midX - width / 2
        y: (ribbon.height - height) / 2
        opacity: ribbon.smoothstep(2 * numberReveal.value - 1)
        visible: text !== "" && opacity > 0
    }
}
