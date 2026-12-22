import QtQuick
import "../styles"

Item {
    id: clawd

    implicitWidth: 24
    implicitHeight: 16
    anchors.verticalCenter: parent.verticalCenter
    anchors.verticalCenterOffset: 2

    property Item visualParent: clawd
    property real homeX: 0
    property real homeY: 0
    property int barHeight: 30
    property real gap: 0
    property real rightZoneStart: 0
    property real rightZoneEnd: 0
    property Item titleTarget: null
    property var quotaTargets: null
    property var prankTargets: ({})
    readonly property var moduleTargets: Object.keys(prankTargets).map(key => prankTargets[key])
    property var sheet: null
    property bool musicPlaying: false
    property string track: ""
    property var limits: []

    readonly property bool sheetReady: sprite.sheetReady
    readonly property int leftLimit: Math.min(0, zoneSpan(-1, -1, 24)[0])
    readonly property bool canRoam: roamStart <= roamEnd
    readonly property int roamStart: zoneSpan(-1, -9, 36)[0]
    readonly property int roamEnd: zoneSpan(-1, -9, 36)[1]
    property int offset: 0
    property int destination: 0
    property int drop: 0
    property int landingTop: -1
    property int airTick: 0
    property int airTicks: 0
    property int takeoffX: 0
    property int takeoffY: 0
    readonly property bool airborne: airTicks > 0
    readonly property string prank: pranks.name
    readonly property var prankNames: pranks.names
    readonly property bool walking: offset !== destination
    readonly property string action: sprite.scene
    property bool ready: false
    property string pending: ""
    property bool playHere: false
    property var queue: []
    property string gait: "Walking"
    readonly property var phases: ["lively", "work", "idea", "wild", "tired", "wake", "idea"]
    property int phase: 0
    property int hold: 0
    property bool dash: false
    property bool evicted: false
    property bool celebration: false
    property var previousLimits: ({})
    readonly property bool hibernating: Object.keys(previousLimits)
        .some(label => Math.round(previousLimits[label]) === 0)
    property double lastWave: -20000
    property bool hoverWaving: false
    property double rightClickAt: -1000
    property int rightClicks: 0
    property string lastClickScene: ""
    readonly property bool idle: !prank && !airborne && !walking && !action && !pending && !hold && queue.length === 0
    readonly property var dances: ["DancingHappy", "BreakDancing", "Hula", "Swaying"]
    readonly property var cheers: ["JumpingHappy", "Excited", "Confetti"]
    readonly property var sighs: ["Disappointed", "Facepalm"]
    readonly property var shortScenes: ["Excited", "Turning", "Waving", "LookingAround",
        "Pointing", "Jumping", "JumpingHappy", "Spark", "Dizzy", "Disappointed",
        "Facepalm", "Confetti", "Desktop", "Laptop", "Thinking",
        "Meditating", "coffee", "cook", "sleep", ...dances]
    readonly property int targetDrop: landingTop >= 0 ? landingTop - Math.round(homeY)
        : offset !== 0 || destination !== 0
        || (sheetReady && (sprite.floorScenes.includes(pending) || sprite.floorScenes.includes(action)))
        ? Math.max(0, barHeight - Math.round(homeY) - implicitHeight) : 0

    signal activated()

    function pick(choices: var): var {
        return choices[Math.floor(Math.random() * choices.length)];
    }

    function zoneEdges(side: int): var {
        return side < 0 ? [10 - gap, -10] : [rightZoneStart, rightZoneEnd];
    }

    function zoneSpan(side: int, left: int, right: int): var {
        const edges = zoneEdges(side);
        return [Math.ceil(edges[0] - left), Math.floor(edges[1] - right)];
    }

    function moveTo(x: int, top = -1, forceJump = false): void {
        const leap = forceJump || airborne || landingTop >= 0 || top >= 0
            || (offset > 0 && x <= 0) || (offset <= 0 && x > 0);
        landingTop = top;
        destination = x;
        if (leap) {
            takeoffX = offset;
            takeoffY = Math.round(homeY) + drop;
            airTicks = Math.max(5, Math.min(16, Math.ceil(Math.abs(x - offset) / 30)));
            airTick = 0;
        }
    }

    function advanceJump(): void {
        airTick++;
        const progress = airTick / airTicks;
        const endY = landingTop >= 0 ? landingTop : destination === 0
            ? Math.round(homeY) : barHeight - implicitHeight;
        const jumps = Math.max(1, Math.floor(airTicks / 5));
        const arc = 12 * Math.abs(Math.sin(Math.PI * progress * jumps));
        offset = Math.round(takeoffX + (destination - takeoffX) * progress);
        const y = Math.round(takeoffY + (endY - takeoffY) * progress - arc);
        drop = Math.max(0, Math.min(barHeight - implicitHeight, y)) - Math.round(homeY);
        sprite.walkDirection = destination < takeoffX ? -1 : 1;
        sprite.gait = "Running";
        sprite.walkStep = airTick % 4;
        if (airTick >= airTicks) {
            airTicks = 0;
            evicted = false;
            sprite.stop();
        }
    }

    function parkAt(x: int, walk = false): void {
        if (walk && x !== offset) {
            if (action)
                sprite.stop();
            sprite.gait = "Walking";
            sprite.walkDirection = Math.sign(x - offset);
            sprite.walkStep = (sprite.walkStep + 1) % sprite.gaits.Walking[1].length;
        } else if (walk) {
            sprite.walkDirection = 0;
        }
        offset = x;
        destination = x;
    }

    function beginPrank(x: int, top: int): void {
        sprite.stop();
        pending = "";
        playHere = false;
        evicted = false;
        hoverWaving = false;
        hold = 0;
        gait = "Running";
        dash = Math.abs(x - offset) > 120;
        moveTo(x, top);
        schedule();
    }

    function finishPrank(ok: bool): void {
        sprite.stop();
        hold = 0;
        dash = false;
        gait = "Walking";
        // He reacts where he is, so the effect follows its cause; only a perch or a lack of room sends him home first.
        const jump = airborne || landingTop >= 0 || (offset !== 0 && !sceneFits(0, 24));
        const fitting = (ok ? cheers : sighs).filter(name => {
            const bounds = sprite.bounds(name);
            return jump || offset === 0 || sceneFits(bounds[0], bounds[1]);
        });
        queue = [fitting.length ? pick(fitting) : "Excited", "home", ...queue];
        if (jump)
            moveTo(0, -1, true);
        else
            parkAt(offset);
        schedule();
    }

    function prankPose(name: string): void {
        sprite.play(name, true);
    }

    function play(name: string): void {
        if (!ready || !visible || hibernating)
            return;
        if (pranks.names.includes(name)) {
            if (pranks.start(name))
                queue = [];
        } else if (sprite.hasScene(name)) {
            pranks.abort();
            startStory([name, "home"]);
        }
    }

    function roam(mode: string): void {
        if (pointer.containsMouse || !canRoam)
            return;
        gait = mode;
        destination = roamStart + Math.floor(Math.random() * (roamEnd - roamStart + 1));
    }

    function homeFits(name: string): bool {
        const bounds = sprite.bounds(name);
        return bounds[1] <= 36 && (bounds[0] >= 0 || gap + bounds[0] >= 10);
    }

    function sceneFits(left: int, right: int): bool {
        const span = zoneSpan(offset > 0 ? 1 : -1, left, right);
        return offset >= span[0] && offset <= span[1];
    }

    function fitsRight(x: int, name: string): bool {
        if (x <= 0)
            return true;
        const bounds = sprite.bounds(name);
        const span = zoneSpan(1, bounds[0], bounds[1]);
        return x >= span[0] && x <= span[1];
    }

    function rightZoneChanged(): void {
        if (ready && !(airborne && destination === 0)
                && ((!airborne && !fitsRight(offset, action)) || !fitsRight(destination, pending))) {
            pranks.cancel();
            moveTo(0, -1, true);
            startStory([]);
            evicted = true;
        } else {
            pranks.abort();
        }
    }

    function startStory(steps: var): void {
        sprite.stop();
        pending = "";
        playHere = false;
        evicted = false;
        hold = 0;
        queue = steps;
        next();
    }

    function next(): void {
        while (queue.length && !airborne && !walking && !pending && !hold && !prank) {
            const step = queue[0];
            queue = queue.slice(1);
            switch (step) {
            case "out":
                roam(Math.random() < 0.75 ? "Walking" : "CrabWalking");
                break;
            case "run":
                roam("Running");
                break;
            case "home":
                gait = "Walking";
                moveTo(0);
                break;
            case "pause":
                hold = 2000 + Math.floor(Math.random() * 4001);
                break;
            case "done":
                phase = (phase + 1) % phases.length;
                break;
            default:
                if (step.startsWith("look:")) {
                    const task = pranks.plan(step.slice(5));
                    sprite.gait = "Walking";
                    sprite.walkDirection = task && task.x < offset ? -1 : 1;
                    hold = 700;
                } else if (step.startsWith("prank:")) {
                    if (!pranks.start(step.slice(6)))
                        queue = [pick(sighs), ...queue];
                } else {
                    prepare(step);
                }
                break;
            }
        }
        schedule();
    }

    function prepare(name: string): void {
        const bounds = sprite.bounds(name);
        if (offset === 0 && homeFits(name)
                && (!sheetReady || !sprite.wideScenes.includes(name) || pointer.containsMouse)) {
            pending = name;
            return;
        }
        if (offset !== 0 && sceneFits(bounds[0], bounds[1])) {
            pending = name;
            return;
        }

        const [left, right] = zoneSpan(-1, bounds[0], bounds[1]);
        if (left <= right) {
            pending = name;
            gait = "Walking";
            moveTo(Math.max(left, Math.min(offset, right)));
        } else if (homeFits(name)) {
            pending = name;
            gait = "Walking";
            moveTo(0);
        }
    }

    function schedule(): void {
        activity.stop();
        if (!ready || !visible || action)
            return;
        if (prank && pranks.phase === "effect")
            return;
        if (hibernating && !airborne && !walking && drop === targetDrop) {
            sprite.play("sleep", true);
            return;
        }
        if (walking && pointer.containsMouse && !airborne && !prank && !hibernating && !evicted && !playHere) {
            sprite.walkDirection = 0;
            return;
        }
        activity.interval = airborne || walking || drop !== targetDrop || pending ? 83
            : hold || (queue.length || prank ? 83 : 2000 + Math.floor(Math.random() * 4001));
        activity.start();
    }

    function advance(): void {
        if (prank && !pranks.checkTarget())
            return;
        if (airborne) {
            advanceJump();
            schedule();
            return;
        }
        const moving = walking || drop !== targetDrop;
        if (drop !== targetDrop)
            drop += Math.sign(targetDrop - drop);

        if (walking && !playHere) {
            const distance = destination - offset;
            // A far prank target is sprinted to, then crept up on over the last 40px.
            const sprint = dash && prank && Math.abs(distance) > 40;
            if (dash && prank)
                gait = sprint ? "Running" : "Walking";
            const strides = sprite.gaits[gait][1];
            sprite.gait = gait;
            sprite.walkDirection = Math.sign(distance);
            const stride = strides[sprite.walkStep % strides.length];
            offset += sprite.walkDirection * (sprint ? Math.min(3 * stride, Math.abs(distance) - 40)
                : Math.min(stride, Math.abs(distance)));
            if (walking) {
                sprite.walkStep = (sprite.walkStep + 1) % strides.length;
                schedule();
                return;
            }
            sprite.stop();
        }
        if (drop !== targetDrop) {
            schedule();
            return;
        }
        if (prank) {
            pranks.arrived();
        } else if (pending) {
            const scene = pending;
            // Only the sleep of the life circle is a long one; a requested "sleep" plays once.
            sprite.play(scene, false, scene === "sleep" && queue.includes("done")
                ? (new Date().getHours() < 7 ? 24 : 10) : 1);
            pending = "";
            playHere = false;
            if (!action)
                next();
        } else if (hold) {
            if (!moving) {
                hold = 0;
                sprite.stop();
                next();
            } else {
                schedule();
            }
        } else if (queue.length) {
            evicted = false;
            next();
        } else if (moving) {
            schedule();
        } else {
            chooseActivity();
        }
    }

    function story(name: string, low: bool, night: bool): var {
        const rest = () => ["pause", pick(["blink", "LookingAroundEyesOnly"])];
        switch (name) {
        case "lively":
            return ["out", "LookingAround", ...rest(), "out", pick(["Turning", "Pointing", "Waving"]),
                "home", ...rest()];
        case "work":
            return [pick(["Laptop", "Desktop"]), pick(["Confetti", "Facepalm"]), ...rest(),
                "coffee", "run", "run", "home", ...rest()];
        case "wild":
            if (low)
                return ["home", "Disappointed", ...rest(), "Meditating", ...rest()];
            return night ? ["out", "Swaying", "home", ...rest()]
                : ["run", "run", "run", pick(["BreakDancing", "Hula"]), "Dizzy", "home", ...rest()];
        case "tired":
            return ["home", "Meditating", "sleep"];
        default:
            return ["blink", "Excited", ...pick([["cook", "JumpingHappy"], ["LookingAround"]]),
                "home", ...rest()];
        }
    }

    function chooseActivity(): void {
        if (celebration) {
            celebration = false;
            startStory(["Confetti", "coffee", "home"]);
            return;
        }
        if (phases[phase] === "idea") {
            const kind = pranks.choose();
            if (kind) {
                startStory(["home", pick(["blink", "LookingAroundEyesOnly"]), "Thinking", "Lightbulb",
                    "look:" + kind, "prank:" + kind, "pause", "blink", "home", "done"]);
                return;
            }
            // No prank possible: skip the phase so the bulb never lights for nothing.
            phase = (phase + 1) % phases.length;
        }
        const steps = story(phases[phase], limits.some(limit => limit.remaining <= 10),
            new Date().getHours() < 7);
        if (musicPlaying && phases[phase] !== "tired")
            steps.unshift(pick(dances), "pause");
        startStory([...steps, "done"]);
    }

    function dance(): void {
        const scene = pick(dances);
        startStory(scene === "BreakDancing" ? [scene, "Dizzy", "home"] : [scene, "home"]);
    }

    function reactToMusic(): void {
        if (ready && visible && !hibernating && musicPlaying && !prank
                && !queue.some(step => step.startsWith("prank:")))
            dance();
    }

    function peek(): void {
        if (action === "sleep")
            sprite.play("sleepPeek");
    }

    function click(button: int): void {
        if (button === Qt.LeftButton)
            activated();
        if (hibernating) {
            if (button === Qt.RightButton)
                peek();
            return;
        }
        if (prank) {
            pranks.abort();
            return;
        }
        activity.stop();
        sprite.stop();
        queue = [];
        pending = "";
        playHere = false;
        hoverWaving = false;
        evicted = false;
        hold = 0;
        let scene;
        if (button === Qt.LeftButton) {
            scene = sheetReady ? pick(["Excited", "JumpingHappy"]) : "JumpingHappy";
        } else {
            const now = Date.now();
            rightClicks = now - rightClickAt <= 350 ? rightClicks + 1 : 1;
            rightClickAt = now;
            const choices = shortScenes.filter(name => name !== lastClickScene
                && (offset === 0 ? homeFits(name) : sprite.bounds(name)[1] <= 36));
            scene = rightClicks === 4 ? "Dizzy" : pick(choices);
            if (rightClicks === 4)
                rightClicks = 0;
            lastClickScene = scene;
            if (rightClicks === 1 && Math.random() < 0.2 && pranks.randomPrank())
                return;
        }
        if (airborne || offset > 0) {
            moveTo(0);
            startStory([scene]);
            return;
        }
        const bounds = sprite.bounds(scene);
        if (offset < 0 && gap + offset + bounds[0] < 10)
            offset = Math.min(0, Math.ceil(10 - gap - bounds[0]));
        if (sheetReady && sprite.floorScenes.includes(scene)) {
            pending = scene;
            playHere = true;
            schedule();
        } else {
            sprite.play(scene);
        }
    }

    onLeftLimitChanged: {
        if (!ready || prank || airborne || offset > 0 || destination > 0)
            return;
        if (offset === 0 && destination === 0) {
            if (action && !homeFits(action)) {
                sprite.stop();
                next();
            }
            return;
        }
        const bounds = sprite.bounds(action || pending);
        if (offset >= leftLimit && destination >= leftLimit
                && (offset === 0 || gap + offset + bounds[0] >= 10)
                && (!pending || destination === 0 || gap + destination + bounds[0] >= 10))
            return;

        offset = Math.max(offset, leftLimit);
        destination = 0;
        if (hibernating) {
            schedule();
            return;
        }
        if (evicted && walking)
            return;
        if (!evicted) {
            sprite.stop();
            pending = "";
            playHere = false;
            gait = "Running";
            evicted = true;
            hold = 0;
            queue = [homeFits("Dizzy") ? pick(["Dizzy", "Disappointed"]) : "Disappointed"];
        }
        schedule();
    }

    onGapChanged: pranks.abort()
    onHomeXChanged: pranks.abort()
    onRightZoneStartChanged: rightZoneChanged()
    onRightZoneEndChanged: rightZoneChanged()

    onLimitsChanged: {
        if (prank === "forge")
            pranks.abort();
        const wasHibernating = hibernating;
        let reset = false;
        // No data keeps the last known state; fresh data replaces it, since an unused window is omitted.
        if (limits.length === 0)
            return;
        const snapshot = {};
        for (const limit of limits) {
            if (!Number.isFinite(limit.remaining))
                continue;
            if (limit.remaining - (previousLimits[limit.label] ?? Infinity) >= 50)
                reset = true;
            snapshot[limit.label] = limit.remaining;
        }
        previousLimits = snapshot;
        if (hibernating) {
            celebration = false;
            if (!wasHibernating && ready && visible) {
                pranks.cancel();
                gait = "Walking";
                moveTo(0);
                hoverWaving = false;
                startStory([]);
            }
            return;
        }
        if (wasHibernating) {
            celebration = false;
            if (ready && visible)
                startStory(["Excited", "Confetti", "home"]);
            return;
        }
        if (reset && action !== "Confetti" && pending !== "Confetti" && !queue.includes("Confetti"))
            celebration = true;
        if (ready && visible && !prank && !airborne && celebration)
            chooseActivity();
    }
    onMusicPlayingChanged: reactToMusic()
    onTrackChanged: reactToMusic()
    onVisibleChanged: {
        if (!visible && ready) {
            pranks.cancel();
            sprite.stop();
            pending = "";
            playHere = false;
            queue = [];
            hold = 0;
            dash = false;
            destination = 0;
            offset = 0;
            drop = 0;
            landingTop = -1;
            airTicks = 0;
            evicted = false;
        }
        schedule();
    }
    Component.onCompleted: {
        ready = true;
        reactToMusic();
        schedule();
    }

    Timer {
        id: activity
        onTriggered: clawd.advance()
    }

    ClawdPranks {
        id: pranks
        host: clawd
    }

    ClawdSprite {
        id: sprite
        objectName: "clawdSprite"

        parent: clawd.visualParent
        x: Math.round(clawd.homeX) + clawd.offset
        y: Math.round(clawd.homeY) + clawd.drop
        z: 1
        visible: clawd.visible
        minimumPropY: -y
        backgroundColor: Theme.bg1
        sheet: clawd.sheet
        onFinished: {
            clawd.hoverWaving = false;
            if (!clawd.prank)
                clawd.next();
        }

        MouseArea {
            id: pointer

            anchors.fill: parent
            enabled: !(clawd.evicted && clawd.airborne)
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: {
                if (clawd.hibernating) {
                    if (containsMouse)
                        clawd.peek();
                    return;
                }
                if (clawd.prank || clawd.airborne)
                    return;
                if (containsMouse && !clawd.action && !clawd.evicted
                        && Date.now() - clawd.lastWave >= 20000) {
                    clawd.lastWave = Date.now();
                    clawd.hoverWaving = sprite.play("Waving");
                } else if (!containsMouse && clawd.hoverWaving && clawd.action === "Waving" && clawd.walking) {
                    clawd.hoverWaving = false;
                    sprite.stop();
                }
                clawd.schedule();
            }
            onClicked: mouse => clawd.click(mouse.button)
        }
    }
}
