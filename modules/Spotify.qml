import QtQuick
import Qt5Compat.GraphicalEffects
import "../core"
import "../styles"

Row {
    id: spotifyRow
    spacing: 8

    property string status: NiriService.spotifyStatus
    property string metadata: NiriService.spotifyMetadata
    property string artUrl: NiriService.spotifyArtUrl

    Item {
        width: 24
        height: 24
        anchors.verticalCenter: parent.verticalCenter
        visible: spotifyRow.artUrl !== ""

        opacity: spotifyRow.status === "Playing" ? 1.0 : 0.6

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
            radius: 4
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
        width: Math.max(spotifyText.implicitWidth, mediaControls.implicitWidth)
        height: 30
        anchors.verticalCenter: parent.verticalCenter

        Text {
            id: spotifyText
            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter
            font.family: Theme.fontFamily
            font.pixelSize: 16

            font.weight: spotifyRow.status === "Playing" ? Font.Bold : Font.Light
            color: spotifyRow.status === "Playing" ? Theme.fg0 : Theme.gray

            Behavior on color { ColorAnimation { duration: 600; easing.type: Easing.InOutQuad } }
            Behavior on font.weight { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }

            opacity: !(hoverHandler.hovered && spotifyRow.status !== "Stopped") ? 1.0 : 0.0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }

            text: (spotifyRow.artUrl === "" ? "  " : "") + spotifyRow.metadata
        }

        Row {
            id: mediaControls
            anchors.centerIn: parent
            spacing: 24

            opacity: hoverHandler.hovered && spotifyRow.status !== "Stopped" ? 1.0 : 0.0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }

            Text {
                text: "◁"
                font.pixelSize: 14
                color: prevMouse.containsMouse ? Theme.fg0 : Theme.gray
                MouseArea {
                    id: prevMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NiriService.spotifyCommand("prev")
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
                    onClicked: NiriService.spotifyCommand("play")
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
                    onClicked: NiriService.spotifyCommand("next")
                }
            }
        }
    }
}
