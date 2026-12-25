import QtQuick
import "../styles"
import "ClawdPrankSteps.js" as Steps

Item {
    id: pranks
    objectName: "clawdPranks"

    required property var host
    readonly property var names: ["hop", "drag", "steal", "nap", "forge", "nudge", "knock",
        ...Object.keys(Steps.scenes)]
    property var recent: []
    property string name: ""
    property var target: null
    property bool requiresTarget: false
    property rect originalBounds
    property string phase: ""
    property int tick: 0
    property int parked: 0
    property int excursion: 0
    property var letter: null
    property string glyph: ""
    property color propColor: Theme.fg0
    property int propX: 9
    property int propY: -13
    property int propTilt: 0
    property int stepIndex: 0
    property bool bite: false
    property string fakeSeconds: ""
    property int clockSecond: 0
    property bool transformed: false
    // A module Clawd stands on is pressed this far down, so that he does not cover it.
    property int down: 0
    property double nextAt: Date.now() + 60000

    function over(item: Item, original = null): bool {
        if (!cursor.hovered)
            return false;
        const point = cursor.point.position;
        const rect = item.mapToItem(host.visualParent, 0, 0, item.width, item.height);
        const base = original ?? rect;
        return point.x >= Math.min(rect.x, base.x) && point.x <= Math.max(rect.x + rect.width, base.x + base.width)
            && point.y >= Math.min(rect.y, base.y) && point.y <= Math.max(rect.y + rect.height, base.y + base.height);
    }

    function checkHover(): void {
        if (target && over(target, originalBounds))
            abort();
    }

    function checkTarget(): bool {
        if (!requiresTarget || (target && (name !== "wifi" || target.status === "wifi")))
            return true;
        abort();
        return false;
    }

    function plan(kind: string): var {
        const left = host.zoneSpan(-1, 0, 24);
        const right = host.zoneSpan(1, 0, 24);
        const scene = Steps.scenes[kind];
        if (scene?.gap) {
            const room = host.zoneSpan(-1, 0, kind === "tower" ? 54 : 44);
            if (room[0] <= room[1])
                return { x: Math.max(room[0], room[1] - 18) };
        } else if (scene?.module) {
            const item = host.prankTargets[scene.module];
            if (!item?.visible || item.width < 16 || right[0] > right[1] || over(item))
                return null;
            if (kind === "wifi" && item.status !== "wifi")
                return null;
            if (kind === "rewind" && !/\d\d:\d\d:\d\d$/.test(item.text))
                return null;
            const localX = kind === "rewind" ? Math.max(0, item.width / 2 - 24)
                : kind === "batteryBite" ? 0 : (item.width - 24) / 2;
            const pos = item.mapToItem(host.visualParent, localX, 0);
            return { item, x: Math.round(pos.x - host.homeX), top: 0 };
        } else if (kind === "hop") {
            if (left[0] <= left[1] && right[0] <= right[1])
                return { x: Math.max(left[0], left[1] - 16), travel: Math.min(right[0] + 34, right[1]) };
        } else if (kind === "steal" || scene?.title) {
            const title = host.titleTarget;
            if (left[0] <= left[1] && title?.visible && title.width > 0 && !over(title)) {
                const candidate = title.letterToSteal(kind === "letterBall");
                if (candidate)
                    return { item: title, x: left[0], move: Math.min(60, left[1] - left[0]), letter: candidate };
            }
        } else if (kind === "drag" || kind === "nudge") {
            if (right[0] > right[1])
                return null;
            const edge = host.homeX + host.zoneEdges(1)[1] + 10;
            for (const item of host.moduleTargets) {
                if (!item?.visible || item.width <= 0 || over(item))
                    continue;
                const pos = item.mapToItem(host.visualParent, 0, 0);
                if (Math.abs(pos.x - edge) > 2)
                    continue;
                const x = right[1] + 8;
                const move = Math.min(23, x - right[0]);
                if (kind === "nudge" || move >= 10)
                    return { item, x, move };
            }
        } else {
            const windows = host.quotaTargets;
            const count = windows?.count ?? 0;
            const first = Math.floor(Math.random() * count);
            for (let i = 0; i < count; i++) {
                const item = windows.itemAt((first + i) % count);
                if (!item?.visible || over(item))
                    continue;
                if ((kind === "forge" || kind === "polish") && item.remaining <= 10)
                    continue;
                const x = kind === "forge" ? item.fakeX - 30
                    : scene?.quota ? item.perchX - 25 : item.perchX - 12;
                const move = scene?.quota ? Math.min(24, Math.floor(item.inkX - x - 24)) : 0;
                if (scene?.quota && move < 8)
                    continue;
                const perch = item.mapToItem(host.visualParent, x, item.perchY);
                return { item, move, x: Math.round(perch.x - host.homeX),
                    top: Math.max(0, Math.round(perch.y) - 16) };
            }
        }
        return null;
    }

    function start(kind: string): bool {
        if (host.hibernating || !host.visible || kind === name || !names.includes(kind))
            return false;
        const task = plan(kind);
        if (!task)
            return false;
        cancel();
        if (task.item)
            originalBounds = task.item.mapToItem(host.visualParent, 0, 0, task.item.width, task.item.height);
        target = task.item ?? null;
        requiresTarget = !!target;
        letter = task.letter ?? null;
        excursion = task.travel ?? task.move ?? 0;
        phase = "approach";
        name = kind;
        // The trip has its own limit; arrived() restarts the watchdog for the effect.
        watchdog.interval = 20000;
        watchdog.restart();
        nextAt = Date.now() + 60000;
        host.beginPrank(task.x, task.top ?? -1);
        return true;
    }

    // A prank that can be played right now, "" if none or it is too soon.
    function choose(): string {
        if (host.hibernating || Date.now() < nextAt)
            return "";
        const first = Math.floor(Math.random() * names.length);
        for (let i = 0; i < names.length; i++) {
            const kind = names[(first + i) % names.length];
            if (!recent.includes(kind) && plan(kind))
                return kind;
        }
        return "";
    }

    function randomPrank(): bool {
        const kind = choose();
        return kind !== "" && start(kind);
    }

    function arrived(): void {
        if (name === "hop" && phase === "approach") {
            phase = "crossing";
            host.gait = "Running";
            host.moveTo(excursion);
            host.schedule();
            return;
        }
        parked = host.offset;
        phase = "effect";
        watchdog.interval = 16000;
        watchdog.restart();
        tick = 0;
        recent = [...recent.slice(-4), name];
        const scene = Steps.scenes[name];
        if (name === "drag" || name === "nudge" || scene?.module) {
            tilt.origin.x = target.width / 2;
            tilt.origin.y = target.height / 2;
            squeeze.origin.x = tilt.origin.x;
            squeeze.origin.y = tilt.origin.y;
            transformed = true;
            target.transform = scene?.module ? [...target.transform, tilt, squeeze, shift]
                : [...target.transform, shift, tilt];
        }
        if (scene?.module) {
            down = name === "clockSwing" ? 5 : 7;
            shift.y = down;
            if (name === "")
                return;
        }
        if (name === "rewind")
            clockSecond = Number(target.text.slice(-2));
        if (name === "nap")
            host.prankPose("sleep", true);
        if (name === "hop")
            host.prankPose("Excited");
        effects.start();
    }

    function step(): void {
        if (!checkTarget())
            return;
        tick++;
        const scene = Steps.scenes[name];
        if (scene) {
            if (tick >= scene.end * Steps.pace) {
                abort(true);
            } else if (scene.steps[stepIndex]?.[0] * Steps.pace === tick) {
                const [, pose, changes] = scene.steps[stepIndex++];
                if (pose)
                    host.prankPose(pose);
                applyStep(changes);
            }
            return;
        }
        // Writing shift/tilt may trip the hover check and end the prank mid-tick.
        switch (name) {
        case "hop":
            if (tick === 24)
                host.prankPose("JumpingHappy");
            if (tick >= 52)
                abort(true);
            break;
        case "drag": {
            // Brace, pull in three jerks, catch breath, push back.
            const pull = tick < 14 ? 0 : tick < 38 ? Math.ceil((tick - 13) / 8) / 3
                : Math.max(0, Math.min(1, (62 - tick) / 12));
            if (tick === 1 || tick === 50)
                host.prankPose("Pointing");
            if (tick === 38)
                host.prankPose("Disappointed");
            if (tick === 62)
                host.prankPose("Excited");
            shift.x = -Math.round(excursion * pull);
            if (name !== "drag")
                return;
            tilt.angle = tick < 38 || (tick >= 50 && tick < 62) ? (tick % 2 ? 3 : -2) : 0;
            if (name !== "drag")
                return;
            host.parkAt(parked + shift.x);
            if (tick >= 70)
                abort(true);
            break;
        }
        case "nudge": {
            const beat = (tick + 16) % 22;
            const kicked = tick >= 6 && tick < 50;
            if (tick === 3)
                host.prankPose("Pointing");
            if (tick === 40)
                host.prankPose("Excited");
            tilt.angle = kicked && beat < 8 ? [-6, -11, 8, -6, 4, -2, 1, 0][beat] : 0;
            if (name !== "nudge")
                return;
            shift.x = kicked && beat < 3 ? -2 : 0;
            if (name !== "nudge")
                return;
            if (tick >= 52)
                abort(true);
            break;
        }
        case "steal": {
            const away = Math.max(0, Math.min(1, (tick - 14) / 16, (72 - tick) / 16));
            const taken = tick >= 12 && tick < 72;
            const toss = tick >= 32 && tick < 54 && tick % 8 < 4;
            if (tick === 1)
                host.prankPose("LookingAroundEyesOnly");
            host.parkAt(parked + Math.round(excursion * away), true);
            if (tick === 32)
                host.prankPose("JumpingHappy");
            if (tick === 72)
                host.prankPose("Waving");
            target.stolenIndex = taken ? letter.index : -1;
            glyph = taken && !(tick >= 46 && tick < 52) ? letter.glyph : "";
            propY = toss ? -17 : -13;
            propTilt = toss ? 18 : 0;
            if (tick >= 84)
                abort(true);
            break;
        }
        case "nap":
            target.trackDip = 1;
            if (tick === 1) {
                host.landingTop++;
                host.drop++;
            }
            if (tick >= 60)
                abort(true);
            break;
        case "forge":
            if (tick === 1)
                host.prankPose("Pointing");
            if (tick >= 4 && tick < 62) {
                const fake = tick < 12 ? 72 : tick < 20 ? 99 : tick < 28 ? 340 : 999;
                target.prankValue = Math.max(fake, Math.round(target.remaining));
                target.inkTilt = tick < 34 && tick % 2 ? -12 : -8;
                target.trackDip = tick >= 28 && tick < 40 ? tick % 2 : 0;
            }
            if (tick === 28)
                host.prankPose("Excited");
            if (tick === 62) {
                target.prankValue = -1;
                host.prankPose("Facepalm");
            }
            if (tick >= 76)
                abort(true);
            break;
        case "knock": {
            const beat = tick % 16;
            target.trackDip = beat === 6 || beat === 7 ? 2 : beat === 8 ? 1 : 0;
            glyph = tick < 48 && beat >= 6 && beat < 11 ? "✦" : "";
            if (tick === 2) {
                host.prankPose("Pointing");
                propColor = "#fabd2f";
                propX = 26;
                propY = -2;
            }
            if (tick === 44)
                host.prankPose("Excited");
            if (tick >= 54)
                abort(true);
            break;
        }
        }
    }

    function applyStep(changes: var): void {
        const kind = name;
        shift.y = changes.y === undefined ? shift.y : down + changes.y;
        if (name !== kind)
            return;
        tilt.angle = changes.angle ?? tilt.angle;
        if (name !== kind)
            return;
        squeeze.xScale = changes.scale ?? squeeze.xScale;
        if (name !== kind)
            return;
        if (changes.dip !== undefined)
            target.trackDip = changes.dip;
        if (changes.shine !== undefined)
            target.trackShine = changes.shine;
        if (changes.hole !== undefined)
            target.stolenIndex = changes.hole ? letter.index : -1;
        if (changes.move !== undefined)
            host.parkAt(parked + Math.round(excursion * changes.move));
        if (changes.seconds !== undefined) {
            fakeSeconds = changes.seconds ? ("0" + ((clockSecond + 60 - changes.seconds) % 60)).slice(-2) : "";
            if (fakeSeconds !== "") {
                if (/\d\d$/.test(target.text))
                    target.text = target.text.slice(0, -2) + "  ";
            } else {
                target.text = Qt.formatDateTime(new Date(), "HH:mm:ss");
            }
        }
        glyph = changes.letter ? letter.glyph : changes.glyph ?? glyph;
        bite = changes.bite ?? bite;
        propColor = changes.color ?? propColor;
        propX = changes.propX ?? propX;
        propY = changes.propY ?? propY;
        propTilt = changes.propTilt ?? propTilt;
    }

    function cancel(): void {
        effects.stop();
        watchdog.stop();
        const item = target;
        const kind = name;
        requiresTarget = false;
        target = null;
        if (item) {
            if (transformed)
                item.transform = Array.from(item.transform)
                    .filter(effect => effect !== shift && effect !== tilt && effect !== squeeze);
            if (kind === "steal" || Steps.scenes[kind]?.title)
                item.stolenIndex = -1;
            if (kind === "rewind" && fakeSeconds !== "")
                item.text = Qt.formatDateTime(new Date(), "HH:mm:ss");
            if (kind === "nap" || kind === "forge" || kind === "knock" || Steps.scenes[kind]?.quota) {
                item.trackDip = 0;
                item.prankValue = -1;
                item.inkTilt = -8;
                item.trackShine = -1;
            }
        }
        transformed = false;
        down = 0;
        shift.x = 0;
        shift.y = 0;
        tilt.angle = 0;
        squeeze.xScale = 1;
        glyph = "";
        propColor = Theme.fg0;
        propX = 9;
        propY = -13;
        propTilt = 0;
        stepIndex = 0;
        fakeSeconds = "";
        bite = false;
        letter = null;
        phase = "";
        name = "";
    }

    function abort(ok = false): void {
        if (!name)
            return;
        cancel();
        host.finishPrank(ok);
    }

    Component.onDestruction: cancel()

    Translate {
        id: shift
        onXChanged: pranks.checkHover()
        onYChanged: pranks.checkHover()
    }
    Rotation {
        id: tilt
        onAngleChanged: pranks.checkHover()
    }
    Scale {
        id: squeeze
        onXScaleChanged: pranks.checkHover()
    }

    HoverHandler {
        id: cursor
        parent: pranks.host.visualParent
        blocking: false
        onPointChanged: pranks.checkHover()
        onHoveredChanged: pranks.checkHover()
    }

    Connections {
        target: pranks.target
        ignoreUnknownSignals: true
        function onWidthChanged() { pranks.abort(); }
        function onHeightChanged() { pranks.abort(); }
        function onVisibleChanged() { pranks.abort(); }
        function onXChanged() { pranks.abort(); }
        function onYChanged() { pranks.abort(); }
        function onActiveWindowChanged() { pranks.abort(); }
        function onTextChanged() {
            if (pranks.name === "rewind" && pranks.fakeSeconds !== "" && /\d\d$/.test(pranks.target.text))
                pranks.target.text = pranks.target.text.slice(0, -2) + "  ";
        }
        function onStatusChanged() { if (pranks.name === "wifi") pranks.checkTarget(); }
        function onRemainingChanged() { if (pranks.name === "forge") pranks.abort(); }
        function onDestroyed() { pranks.abort(); }
    }

    Timer { id: effects; interval: 83; repeat: true; onTriggered: pranks.step() }
    Timer { id: watchdog; interval: 16000; onTriggered: pranks.abort() }

    Text {
        parent: pranks.host.visualParent
        visible: pranks.host.visible && text !== ""
        text: pranks.glyph
        x: Math.round(pranks.host.homeX) + pranks.host.offset + pranks.propX
        y: Math.max(0, Math.round(pranks.host.homeY) + pranks.host.drop + pranks.propY)
        z: 2
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.bold: true
        color: pranks.propColor
        rotation: pranks.propTilt
    }

    Rectangle {
        parent: pranks.host.visualParent
        z: 0.5
        visible: pranks.bite
        x: Math.round(pranks.originalBounds.x) + 5
        y: Math.round(pranks.originalBounds.y + pranks.originalBounds.height / 2) - 6 + pranks.down
        width: 7
        height: 6
        color: Theme.bg1
    }

    Item {
        parent: pranks.host.visualParent
        z: 0.5
        visible: pranks.fakeSeconds !== ""
        x: Math.round(pranks.originalBounds.x + pranks.originalBounds.width - width)
        y: Math.round(pranks.originalBounds.y) + pranks.down
        width: Math.ceil(seconds.implicitWidth)
        height: Math.round(pranks.originalBounds.height)
        Text {
            id: seconds
            anchors.fill: parent
            topPadding: pranks.name === "rewind" && pranks.target ? pranks.target.topPadding : 0
            text: pranks.fakeSeconds
            font: pranks.name === "rewind" && pranks.target ? pranks.target.font
                : Qt.font({ family: Theme.fontFamily, pixelSize: Theme.fontSize })
            verticalAlignment: pranks.name === "rewind" && pranks.target ? pranks.target.verticalAlignment : Text.AlignTop
            color: "#d97757"
        }
    }
}
