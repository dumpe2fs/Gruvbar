import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell.Io
import "../styles"

Row {
    id: spotifyRow
    spacing: 8
    
    property string status: "Stopped"
    property string metadata: "Not running"
    property string artUrl: ""

    Item {
        width: 24
        height: 24
        anchors.verticalCenter: parent.verticalCenter
        visible: spotifyRow.artUrl !== ""
        
        opacity: spotifyRow.status === "Playing" ? 1.0 : 0.6
        
        // Плавное затухание картинки
        Behavior on opacity {
            NumberAnimation { duration: 600; easing.type: Easing.InOutQuad }
        }

        Image {
            id: albumArtImg
            anchors.fill: parent
            sourceSize: Qt.size(64, 64) 
            fillMode: Image.PreserveAspectCrop
            source: spotifyRow.artUrl
            visible: false
        }

        Rectangle {
            id: roundMask
            anchors.fill: parent
            radius: 4 // Слегка закругленные углы
            color: "black"
            visible: false
        }

        OpacityMask {
            anchors.fill: parent
            source: albumArtImg
            maskSource: roundMask
        }
    }

    HoverHandler {
        id: hoverHandler
    }

    Item {
        // Замораживаем ширину по самому широкому контенту (тексту или кнопкам).
        // Это предотвратит сдвиг модуля и обложки при наведении!
        width: Math.max(spotifyText.implicitWidth, mediaControls.implicitWidth)
        height: 30
        anchors.verticalCenter: parent.verticalCenter

        Text {
            id: spotifyText
            anchors.verticalCenter: parent.verticalCenter
            // Текст всегда по центру этой фиксированной области
            anchors.horizontalCenter: parent.horizontalCenter
            font.family: Theme.fontFamily
            font.pixelSize: 16
            
            // При проигрывании — жирный (как сейчас), при затухании — тонкий
            font.weight: spotifyRow.status === "Playing" ? Font.Bold : Font.Light
            color: spotifyRow.status === "Playing" ? Theme.fg0 : Theme.gray

            // Плавные затухания
            Behavior on color { ColorAnimation { duration: 600; easing.type: Easing.InOutQuad } }
            Behavior on font.weight { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }

            // Плавный transition в apple-стиле
            opacity: !(hoverHandler.hovered && spotifyRow.status !== "Stopped") ? 1.0 : 0.0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }

            text: (spotifyRow.artUrl === "" ? "  " : "") + spotifyRow.metadata
        }

        Row {
            id: mediaControls
            anchors.centerIn: parent // Кнопки всегда точно посредине контейнера
            spacing: 24
            
            // Плавное появление
            opacity: hoverHandler.hovered && spotifyRow.status !== "Stopped" ? 1.0 : 0.0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }

            Process { id: prevProc; command: ["playerctl", "-p", "spotify", "previous"]; running: false }
            Process { id: playProc; command: ["playerctl", "-p", "spotify", "play-pause"]; running: false }
            Process { id: nextProc; command: ["playerctl", "-p", "spotify", "next"]; running: false }

            Text {
                text: "◁"
                font.pixelSize: 14
                color: prevMouse.containsMouse ? Theme.fg0 : Theme.gray
                MouseArea {
                    id: prevMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: prevProc.running = true
                }
            }

            Text {
                text: spotifyRow.status === "Playing" ? "⏸" : "▶"
                font.pixelSize: 14
                color: playMouse.containsMouse ? Theme.fg0 : Theme.gray
                MouseArea {
                    id: playMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: playProc.running = true
                }
            }

            Text {
                text: "▷"
                font.pixelSize: 14
                color: nextMouse.containsMouse ? Theme.fg0 : Theme.gray
                MouseArea {
                    id: nextMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: nextProc.running = true
                }
            }
        }
    }

    Process {
        id: spotifyProcess
        // playerctl --follow blocks and outputs a new line instantly when state or metadata changes!
        // 2>/dev/null suppresses errors if spotify isn't running
        command: ["bash", "-c", "playerctl -p spotify metadata --format '{{status}}|{{artist}} - {{title}}|{{mpris:artUrl}}' --follow 2>/dev/null"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                var parts = data.split('|')
                if (parts.length >= 3) {
                    spotifyRow.status = parts[0].trim()
                    spotifyRow.metadata = parts[1].trim()
                    spotifyRow.artUrl = parts[2].trim()
                } else if (parts.length >= 2) {
                    spotifyRow.status = parts[0].trim()
                    spotifyRow.metadata = parts[1].trim()
                    spotifyRow.artUrl = ""
                }
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: {
            if (!spotifyProcess.running) {
                spotifyRow.status = "Stopped"
                spotifyRow.metadata = "Not running"
                spotifyRow.artUrl = ""
                spotifyProcess.running = true
            }
        }
    }
}
