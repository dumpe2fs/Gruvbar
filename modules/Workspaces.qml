import QtQuick
import QtQml.Models
import Quickshell.Io
import "../styles"
import "../core"

ListView {
    id: workspacesList
    height: 30
    width: count * 36
    orientation: ListView.Horizontal
    interactive: false
    spacing: 4

    model: ListModel { id: wsModel }

    delegate: Rectangle {
        width: 32
        height: 30
        color: model.urgent ? Theme.red : (model.active ? Theme.yellow : Theme.bg2)

        Text {
            anchors.centerIn: parent
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: Theme.fg0
            text: {
                var icons = { "1": "󰈹", "2": "", "3": "", "4": "󰓇" }
                return icons[model.name] !== undefined ? icons[model.name] : model.name
            }
        }

        Process {
            id: clickProc
            command: ["niri", "msg", "action", "focus-workspace", model.name]
            running: false
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: clickProc.running = true
        }
    }

    Connections {
        target: NiriService
        function onWorkspacesChanged() {
            var wss = NiriService.workspaces
            if (!wss || !Array.isArray(wss)) return

            // Sort workspaces by index
            var sortedWss = wss.slice().sort((a, b) => (a.idx !== undefined ? a.idx : 0) - (b.idx !== undefined ? b.idx : 0))
            
            var newModelData = []
            for (var i = 0; i < sortedWss.length; i++) {
                var ws = sortedWss[i]
                var is_empty = ws.active_window_id === null
                var is_active = ws.is_active || ws.is_focused || false
                var is_urgent = ws.is_urgent || false

                if (is_empty && !is_active && !is_urgent) continue

                var identifier = ws.name ? ws.name.toString() : (ws.idx !== undefined ? ws.idx.toString() : (i+1).toString())
                newModelData.push({
                    name: identifier,
                    active: is_active,
                    urgent: is_urgent
                })
            }

            // Compare new data with current model to avoid redundant updates
            var currentData = []
            for (var k = 0; k < wsModel.count; k++) {
                var item = wsModel.get(k)
                currentData.push({ name: item.name, active: item.active, urgent: item.urgent })
            }

            if (JSON.stringify(newModelData) !== JSON.stringify(currentData)) {
                 wsModel.clear()
                 for (var j = 0; j < newModelData.length; j++) {
                     wsModel.append(newModelData[j])
                 }
            }
        }
    }
}
