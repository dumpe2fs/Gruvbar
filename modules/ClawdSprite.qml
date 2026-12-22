pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: sprite

    implicitWidth: 24
    implicitHeight: 16
    antialiasing: false

    property color backgroundColor: "#282828"
    property int minimumPropY: -16
    property var sheet: null
    readonly property bool sheetReady: !!sheet && atlas.status === Image.Ready
    readonly property var rows: {
        const byName = Object.create(null);
        for (const row of sheet?.rows ?? [])
            byName[row.name] = row;
        return byName;
    }
    readonly property var wideScenes: ["BreakDancing", "Confetti", "Desktop", "Laptop", "Spark"]
    readonly property var floorScenes: ["BreakDancing", "Confetti", "Jumping", "JumpingHappy",
        "Lightbulb", "Spark", "Thinking"]
    readonly property var gaits: ({
        Walking: [9, [2, 2, 3, 2, 2]],
        CrabWalking: [4, [1, 2, 1, 2]],
        Running: [4, [4, 4, 5, 4]]
    })
    readonly property var fallback: ({
        Waving: "wave", Excited: "jump", Jumping: "jump", JumpingHappy: "jump",
        Laptop: "laptop", Desktop: "laptop", DancingHappy: "dance", BreakDancing: "dance",
        Hula: "dance", Swaying: "dance", LookingAround: "look", LookingAroundEyesOnly: "look",
        Thinking: "look", Lightbulb: "look", Pointing: "wave", Turning: "look",
        Spark: "wave", Confetti: "jump", Facepalm: "blink", Disappointed: "look",
        Dizzy: "look", Meditating: "sleep"
    })
    property string gait: "Walking"
    property int walkDirection: 0
    property int walkStep: 0
    readonly property bool playing: scene !== ""
    property string scene: ""
    property int frameIndex: 0
    property bool looping: false
    property int repeats: 1
    property var activeClip: null
    property string drawnName: ""
    readonly property var neutral: ({})
    property var pose: drawnName ? scenes[drawnName][frameIndex][0] : walkPose
    property string displayName: playing ? activeClip?.name ?? ""
        : walkDirection ? gait : "Thinking"
    property int displayFrame: playing ? (activeClip?.first ?? 0) + frameIndex
        : walkDirection ? gaits[gait][0] + walkStep % gaits[gait][1].length : 0
    readonly property var displayRow: rows[displayName]
    readonly property bool official: sheetReady && !!displayRow
    property bool mirror: !playing && walkDirection < 0
    readonly property var walkPose: walkDirection === 0 ? neutral : ({
        eyes: walkDirection < 0 ? "left" : "right",
        turn: walkDirection,
        lift: walkStep % 2,
        feet: walkStep % 2 ? [0, -2, 0, -2] : [-2, 0, -2, 0]
    })

    signal finished()

    readonly property var scenes: ({
        blink: [
            [{ eyes: "closed" }, 100]
        ],
        look: [
            [{ eyes: "left" }, 260],
            [neutral, 100],
            [{ eyes: "right" }, 320]
        ],
        wave: [
            [{ arm: "up" }, 130],
            [{ arm: "out", eyes: "happy" }, 140],
            [{ arm: "up", eyes: "happy" }, 130],
            [{ arm: "out", eyes: "happy" }, 140],
            [{ arm: "up" }, 180]
        ],
        jump: [
            [{ top: 3, eyes: "closed" }, 110],
            [{ top: -2, lift: 4, arm: "both", eyes: "happy" }, 100],
            [{ lift: 7, arm: "both", eyes: "happy" }, 150],
            [{ top: -1, lift: 3, eyes: "happy" }, 100],
            [{ top: 4, eyes: "closed" }, 120]
        ],
        coffee: [
            [{ prop: "coffee", eyes: "right" }, 330],
            [{ prop: "coffee", phase: 1, eyes: "right" }, 380],
            [{ prop: "coffee", phase: 2, eyes: "closed" }, 430],
            [{ prop: "coffee", phase: 1, eyes: "happy" }, 450]
        ],
        laptop: [
            [{ prop: "laptop", turn: 1, eyes: "profile" }, 240],
            [{ prop: "laptop", turn: 1, eyes: "profile", phase: 1 }, 100],
            [{ prop: "laptop", turn: 1, eyes: "profile", phase: 2 }, 100],
            [{ prop: "laptop", turn: 1, eyes: "profile", phase: 1 }, 100],
            [{ prop: "laptop", turn: 1, eyes: "profile", phase: 2 }, 100],
            [{ prop: "laptop", turn: 1, eyes: "profile", phase: 1 }, 100],
            [{ prop: "laptop", turn: 1, eyes: "profile", phase: 2 }, 100],
            [{ prop: "laptop", turn: 1, eyes: "closed" }, 250]
        ],
        dance: [
            [{ prop: "phones", eyes: "happy" }, 160],
            [{ prop: "phones", eyes: "happy", sway: -2, lift: 1, feet: [0, -1, 0, -1] }, 160],
            [{ prop: "phones", eyes: "happy", top: 1 }, 160],
            [{ prop: "phones", eyes: "happy", sway: 2, lift: 1, feet: [-1, 0, -1, 0] }, 160],
            [{ prop: "phones", eyes: "happy" }, 160],
            [{ prop: "phones", eyes: "happy", sway: -2, lift: 1, feet: [0, -1, 0, -1] }, 160],
            [{ prop: "phones", eyes: "happy", sway: 2, lift: 1, feet: [-1, 0, -1, 0] }, 160]
        ],
        cook: [
            [{ prop: "cook", eyes: "right" }, 320],
            [{ prop: "cook", eyes: "right", phase: 1 }, 140],
            [{ prop: "cook", eyes: "right", phase: 2 }, 130],
            [{ prop: "cook", eyes: "right", phase: 3 }, 140],
            [{ prop: "cook", eyes: "happy" }, 420]
        ],
        sleep: [
            [{ top: 3, eyes: "closed" }, 600],
            [{ top: 4, eyes: "closed", prop: "sleep" }, 550],
            [{ top: 4, eyes: "closed", prop: "sleep", phase: 1 }, 450],
            [{ top: 3, eyes: "closed", prop: "sleep", phase: 2 }, 500]
        ],
        sleepPeek: [
            [{ top: 3, eyes: "half" }, 600],
            [{ top: 4, eyes: "half" }, 400]
        ]
    })

    function bounds(name: string): var {
        if (sheetReady && rows[name])
            return [rows[name].left, rows[name].right];
        switch (fallback[name] || name) {
        case "dance": return [-2, 26];
        case "wave": return [0, 25];
        case "coffee": return [0, 32];
        case "cook":
        case "laptop": return [0, 35];
        case "sleep": return [0, 31];
        default: return [0, 24];
        }
    }

    function hasScene(name: string): bool {
        return !!rows[name] || Object.prototype.hasOwnProperty.call(fallback, name)
            || Object.prototype.hasOwnProperty.call(scenes, name);
    }

    function play(name: string, loop = false, count = 1): bool {
        stop();
        if (sheetReady && name === "blink" && rows.Disappointed?.frames > 7)
            activeClip = { name: "Disappointed", first: 6, count: 2 };
        else if (sheetReady && rows[name])
            activeClip = { name, first: 0, count: rows[name].frames };
        else
            drawnName = fallback[name] || (Object.prototype.hasOwnProperty.call(scenes, name) ? name : "");
        if (!activeClip && !drawnName)
            return false;
        looping = loop;
        repeats = count;
        scene = name;
        frames.start();
        return true;
    }

    function stop(): void {
        frames.stop();
        looping = false;
        repeats = 1;
        drawnName = "";
        scene = "";
        activeClip = null;
        frameIndex = 0;
        walkDirection = 0;
        walkStep = 0;
    }

    Timer {
        id: frames

        interval: sprite.drawnName ? sprite.scenes[sprite.drawnName][sprite.frameIndex][1] : 83
        onTriggered: {
            if (!sprite.visible) {
                sprite.stop();
            } else if (sprite.frameIndex + 1 < (sprite.activeClip?.count ?? sprite.scenes[sprite.drawnName].length)) {
                sprite.frameIndex++;
                restart();
            } else if (sprite.looping || sprite.repeats > 1) {
                sprite.repeats--;
                sprite.frameIndex = 0;
                restart();
            } else {
                sprite.stop();
                sprite.finished();
            }
        }
    }

    Item {
        x: -(sprite.sheet?.anchor[0] ?? 0)
        y: sprite.height - (sprite.sheet?.anchor[1] ?? 0)
        width: sprite.sheet?.cellW ?? 0
        height: sprite.sheet?.cellH ?? 0
        clip: true
        visible: sprite.official

        transform: Scale {
            origin.x: (sprite.sheet?.anchor[0] ?? 0) + 12
            xScale: sprite.mirror ? -1 : 1
        }

        Image {
            id: atlas

            source: sprite.sheet?.source ?? ""
            smooth: false
            asynchronous: true
            x: sprite.displayRow ? -(sprite.displayFrame % sprite.sheet.cols) * sprite.sheet.cellW : 0
            y: sprite.displayRow ? -(sprite.displayRow.row + Math.floor(sprite.displayFrame / sprite.sheet.cols))
                * sprite.sheet.cellH : 0
        }
    }

    onVisibleChanged: {
        if (!visible)
            stop();
    }

    readonly property var pixels: {
        const p = pose;
        const orange = "#d97757";
        const shade = "#be684d";
        const eyeColor = "#141413";
        const cream = "#fff1d8";
        const steel = "#a6b8c8";
        const blue = "#65addb";
        const green = "#a8ce64";
        const top = p.top || 0;
        const lift = p.lift || 0;
        const sway = p.sway || 0;
        const phase = p.phase || 0;
        const rects = [];
        const add = (x, y, w, h, color) => rects.push([x, y, w, h, color]);
        const body = (x, y, w, h, color) => add(x + sway, y - lift, w, h, color);

        body(4, top, 16, 12 - top, orange);
        if (p.turn)
            body(p.turn > 0 ? 4 : 17, top, 3, 12 - top, shade);
        if (p.arm === "both") {
            body(3, top - 2, 3, 5, orange);
            body(18, top - 2, 3, 5, orange);
        } else {
            body(0, 4 + Math.floor(top / 2), 4, 4, orange);
            if (p.arm === "up") {
                body(20, 4, 3, 4, orange);
                body(22, -2, 2, 7, orange);
            } else if (p.arm === "out") {
                body(20, 4, 3, 4, orange);
                body(23, 2, 2, 4, orange);
            } else if (p.prop === "laptop") {
                body(20, phase === 1 ? 7 : 9, phase === 2 ? 6 : 5, 2, orange);
            } else {
                body(20, 4 + Math.floor(top / 2), 4, 4, orange);
            }
        }

        const feet = [4, 8, 14, 18];
        for (let i = 0; i < feet.length; i++)
            body(feet[i], 12, 2, 4 + (p.feet ? p.feet[i] : 0), orange);

        const eyes = p.prop === "laptop" ? [16] : [6, 16];
        const shift = p.eyes === "left" ? -1 : p.eyes === "right" ? 1 : 0;
        for (const x of eyes) {
            if (p.eyes === "closed") {
                body(x - 1, top + 3, 4, 1, eyeColor);
            } else if (p.eyes === "half") {
                body(x, top + 3, 2, 1, eyeColor);
            } else if (p.eyes === "happy") {
                body(x, top + 3, 2, 1, eyeColor);
                body(x - 1, top + 4, 1, 2, eyeColor);
                body(x + 2, top + 4, 1, 2, eyeColor);
            } else {
                body(x + shift, top + 2, 2, 2, eyeColor);
            }
        }

        switch (p.prop) {
        case "coffee": {
            const x = phase === 2 ? 19 : 23;
            const y = phase === 2 ? 4 : 7;
            add(x, y, 6, 5, cream);
            add(x + 1, y - 1, 4, 1, "#a65a36");
            add(x + 6, y + 1, 2, 3, cream);
            add(x + 6, y + 2, 1, 1, backgroundColor);
            add(x + 1, y - 4, 1, 2, steel);
            add(x + 2 + (phase % 2), y - 6, 1, 2, steel);
            break;
        }
        case "laptop":
            add(23, 12, 12, 2, steel);
            add(28, 9, 4, 3, steel);
            add(30, 6, 4, 3, steel);
            add(32, 4, 3, 2, steel);
            add(29, 9, 1, 2, "#576d80");
            add(31, 6, 1, 3, "#576d80");
            add(33, 5, 1, 1, "#576d80");
            add(24, 12, 5, 1, "#576d80");
            break;
        case "phones":
            body(6, -5, 12, 2, blue);
            body(3, -3, 3, 3, blue);
            body(18, -3, 3, 3, blue);
            body(2, 0, 3, 6, "#347fb2");
            body(19, 0, 3, 6, "#347fb2");
            body(2, 1, 2, 4, blue);
            body(20, 1, 2, 4, blue);
            break;
        case "cook": {
            add(5, -7, 5, 4, cream);
            add(9, -9, 6, 5, cream);
            add(14, -7, 5, 4, cream);
            add(6, -5, 12, 5, cream);
            add(7, -2, 10, 2, "#cec4ae");
            const panY = phase === 1 ? 5 : 8;
            add(21, panY - 1, 6, 1, steel);
            add(26, panY - 1, 9, 2, steel);
            add(27, panY + 1, 7, 1, "#576d80");
            const foodY = [6, 1, -5, -1][phase];
            add(29, foodY, 3, 2, green);
            add(30, foodY - 1, 1, 1, green);
            break;
        }
        case "sleep": {
            const x = 21 + 3 * phase;
            const y = Math.max(minimumPropY, -1 - 3 * phase);
            add(x, y, 4, 1, blue);
            add(x + 2, y + 1, 1, 1, blue);
            add(x + 1, y + 2, 1, 1, blue);
            add(x, y + 3, 4, 1, blue);
            break;
        }
        }

        return rects;
    }

    Repeater {
        model: 24

        Rectangle {
            required property int index
            readonly property var pixel: sprite.pixels[index]
            visible: !sprite.official && pixel !== undefined
            x: pixel ? pixel[0] : 0
            y: pixel ? pixel[1] : 0
            width: pixel ? pixel[2] : 0
            height: pixel ? pixel[3] : 0
            color: pixel ? pixel[4] : "transparent"
            antialiasing: false
        }
    }
}
