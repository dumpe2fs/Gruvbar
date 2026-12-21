import Quickshell
import "core"

ShellRoot {
    id: root

    Variants {
        model: {
            const screens = Quickshell.screens;
            const main = screens.find(s => s.name === "DP-2")
                || screens.find(s => s.name === "HDMI-A-1")
                || screens.find(s => s.name === "eDP-1")
                || screens[0];
            return main ? [main] : [];
        }

        Main {
            required property var modelData
            screen: modelData
        }
    }
}
