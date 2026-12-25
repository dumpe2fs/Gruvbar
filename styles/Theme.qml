pragma Singleton

import QtQuick

QtObject {
    id: qstTheme

    // Gruvbox Dark Hard Palette
    readonly property color bg0: "#1d2021"
    readonly property color bg1: "#282828"
    readonly property color bg2: "#32302f"
    readonly property color fg0: "#ebdbb2"
    readonly property color fg1: "#d5c4a1"
    readonly property color gray: "#928374"
    readonly property color red: "#cc241d"
    readonly property color green: "#98971a"
    readonly property color yellow: "#d79921"
    readonly property color blue: "#458588"
    readonly property color purple: "#b16286"
    readonly property color aqua: "#689d6a"
    readonly property color orange: "#d65d0e"

    // Font Configuration
    readonly property string fontFamily: "JetBrainsMono Nerd Font"
    readonly property int fontSize: 18

    // Motion: one rhythm for the whole bar
    readonly property int durFast: 120   // hover, press, color shifts
    readonly property int durMed: 220    // value changes, show/hide, width
    readonly property int durSlow: 360   // popups, larger layout moves
    readonly property int easeOut: Easing.OutCubic
    readonly property int easeInOut: Easing.InOutCubic

    readonly property int workspaceFocusStiffness: 1391
    readonly property real workspaceFocusDamping: 0.67
    readonly property real workspaceFocusStretch: 1.5
    readonly property real workspaceFocusMinWidth: 0.48
    readonly property real workspaceFocusGlow: 1
    readonly property int titleLensDuration: 195
    readonly property real titleLensBlur: 0.78
    readonly property real titleLensGlow: 0.25
    readonly property bool reduceMotion:
        Application.styleHints.accessibility.motionPreference === Qt.ReducedMotion

    // Surfaces
    readonly property int radius: 8
    readonly property color barBg: Qt.alpha(bg1, 0.6)
    readonly property color hoverBg: bg2
}
