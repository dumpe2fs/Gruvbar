.pragma library

// Each row is [beat, pose, visual changes]. Values hold until the next row; poses loop.
var pace = 3; // 83ms ticks per beat

var scenes = {
    clockSwing: { module: "clock", end: 19, steps: [
        [1, "Waving", { angle: -5, y: 2 }],
        [4, "", { angle: 7, y: 1 }],
        [7, "", { angle: -5, y: 2 }],
        [10, "", { angle: 3, y: 1 }],
        [13, "Excited", { angle: -2, y: 0 }],
        [16, "", { angle: 0 }]
    ] },
    rewind: { module: "clock", end: 25, steps: [
        [2, "Pointing", { seconds: 1 }],
        [5, "", { seconds: 2 }],
        [8, "", { seconds: 3 }],
        [11, "", { seconds: 4 }],
        [14, "", { seconds: 5 }],
        [17, "Dizzy", { seconds: 7 }],
        [21, "", { seconds: 0 }]
    ] },
    charge: { module: "battery", end: 25, steps: [
        [2, "JumpingHappy", { glyph: "ϟ", propX: 25, propY: 2, color: "#fabd2f", y: 2 }],
        [6, "", { glyph: "ϟϟ", y: 0 }],
        [10, "", { glyph: "ϟ", y: 1 }],
        [14, "Excited", { glyph: "+", color: "#b8bb26", y: 0 }],
        [20, "", { glyph: "" }]
    ] },
    batteryBite: { module: "battery", end: 21, steps: [
        [3, "Pointing", { bite: true, glyph: "▪", color: "#b8bb26", propX: 20, propY: 4 }],
        [7, "LookingAroundEyesOnly", { propX: 12, propY: -4 }],
        [12, "", { glyph: "", propY: 4 }],
        [15, "Facepalm", { bite: false, glyph: "▪", propX: 20 }],
        [17, "", { glyph: "" }]
    ] },
    compress: { module: "memory", end: 24, steps: [
        [1, "Pointing", { scale: 0.92, y: 1 }],
        [5, "", { scale: 0.78, y: 2 }],
        [9, "", { scale: 0.62, y: 2 }],
        [13, "Disappointed", { scale: 0.73, y: 1 }],
        [17, "Excited", { scale: 1.05, y: 0 }],
        [20, "", { scale: 1 }]
    ] },
    wifi: { module: "network", end: 22, steps: [
        [2, "Waving", { glyph: "▂", color: "#83a598", propX: 26, propY: 0, angle: -4 }],
        [5, "", { glyph: "▂▄", angle: 4 }],
        [8, "", { glyph: "▂▄▆", angle: -3 }],
        [11, "", { glyph: "▂", angle: 3 }],
        [14, "Excited", { glyph: "▂▄▆", angle: 0 }],
        [19, "", { glyph: "" }]
    ] },
    flipLayout: { module: "layout", end: 24, steps: [
        [2, "Pointing", { angle: 42 }],
        [4, "", { angle: 100 }],
        [6, "", { angle: 180 }],
        [10, "Excited", {}],
        [17, "", { angle: 235 }],
        [19, "", { angle: 310 }],
        [21, "", { angle: 360 }]
    ] },
    letterBall: { title: true, end: 24, steps: [
        [2, "Pointing", { hole: true, letter: true, propX: 3, propY: -3 }],
        [5, "", { move: 0.3, propX: 20, propY: 0 }],
        [8, "", { move: 0.65, propX: 22, propY: -7, propTilt: 40 }],
        [11, "JumpingHappy", { move: 1, propX: 15, propY: -3, propTilt: 78 }],
        [15, "", { move: 0.65, propX: 10, propY: 1, propTilt: 0 }],
        [18, "", { move: 0.3, propX: 7 }],
        [21, "", { move: 0, hole: false, glyph: "" }]
    ] },
    slide: { quota: true, end: 22, steps: [
        [1, "Hula", { dip: 1 }],
        [4, "", { move: 0.2 }],
        [7, "", { move: 0.5, dip: 0 }],
        [10, "", { move: 0.8, dip: 1 }],
        [13, "Excited", { move: 1, dip: 0 }],
        [17, "", { move: 0.75 }]
    ] },
    polish: { quota: true, end: 23, steps: [
        [2, "Pointing", { shine: 0.12, glyph: "▰", propX: 21, propY: 5, color: "#fbf1c7" }],
        [5, "", { shine: 0.3, move: 0.2 }],
        [8, "", { shine: 0.5, move: 0.5 }],
        [11, "", { shine: 0.7, move: 0.75 }],
        [14, "", { shine: 0.93, move: 1 }],
        [17, "Excited", { glyph: "✦", propY: -4, color: "#fabd2f", shine: -1 }],
        [21, "", { glyph: "" }]
    ] },
    fish: { gap: true, end: 26, steps: [
        [1, "Pointing", { glyph: "─┐", propX: 18, propY: -5 }],
        [5, "", { glyph: "─┐\n │" }],
        [12, "", { glyph: "─┐\n ╵" }],
        [16, "JumpingHappy", { glyph: "><>", propX: 21, propY: -8, color: "#83a598" }],
        [20, "", { propY: 0 }],
        [24, "", { glyph: "" }]
    ] },
    tower: { gap: true, end: 25, steps: [
        [2, "Pointing", { glyph: "▂", propX: 27, propY: 2, color: "#fabd2f" }],
        [5, "", { glyph: "▄", color: "#d79921" }],
        [8, "", { glyph: "▆", color: "#d97757" }],
        [11, "Excited", { glyph: "█", propY: 0, color: "#d65d0e" }],
        [16, "Dizzy", { glyph: "▆", propTilt: 28, propX: 29, propY: 2 }],
        [19, "", { glyph: "▂▃", propTilt: 0, propX: 31, propY: 6 }],
        [22, "", { glyph: "▪", propX: 37 }]
    ] }
};
