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
    property string displayedMetadata: metadata
    property string displayedArtUrl: artUrl
    property bool trackVisible: status === "Playing"
    visible: width > 0
    width: trackVisible ? content.implicitWidth : 0
    clip: true
    Behavior on width { NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut } }

    // Fade only while shown; while hidden or collapsing the old text stays (no "Not running" flash).
    onMetadataChanged: {
        if (trackVisible)
            trackFade.restart();
    }
    onArtUrlChanged: {
        if (trackVisible)
            artFade.restart();
    }
    onTrackVisibleChanged: {
        if (trackVisible) {
            displayedMetadata = metadata;
            displayedArtUrl = artUrl;
        } else {
            trackFade.stop();
            artFade.stop();
            spotifyText.opacity = 1;
            albumArt.opacity = 1;
        }
    }

    SequentialAnimation {
        id: trackFade
        NumberAnimation { target: spotifyText; property: "opacity"; to: 0; duration: Theme.durFast; easing.type: Theme.easeOut }
        PropertyAction { target: spotifyRow; property: "displayedMetadata"; value: spotifyRow.metadata }
        NumberAnimation { target: spotifyText; property: "opacity"; to: 1; duration: Theme.durFast; easing.type: Theme.easeOut }
    }

    SequentialAnimation {
        id: artFade
        NumberAnimation { target: albumArt; property: "opacity"; to: 0; duration: Theme.durFast; easing.type: Theme.easeOut }
        PropertyAction { target: spotifyRow; property: "displayedArtUrl"; value: spotifyRow.artUrl }
        NumberAnimation { target: albumArt; property: "opacity"; to: 1; duration: Theme.durFast; easing.type: Theme.easeOut }
    }

    Item {
        id: content
        implicitWidth: art.width + (art.visible ? spotifyRow.spacing : 0) + textHolder.width
        height: 30

        Item {
            id: art
            width: spotifyRow.displayedArtUrl === "" ? 0 : 24
            height: 24
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: width > 0
            clip: true
            Behavior on width { NumberAnimation { duration: Theme.durMed; easing.type: Theme.easeOut } }

            Image {
                id: albumArt
                anchors.fill: parent
                sourceSize: Qt.size(64, 64)
                fillMode: Image.PreserveAspectCrop
                source: spotifyRow.displayedArtUrl
                opacity: 1
                Behavior on opacity { NumberAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
            }
            Rectangle { anchors.fill: parent; radius: 4; color: "transparent"; border.color: "transparent" }
        }

        Item {
            id: textHolder
            x: art.width + (art.visible ? spotifyRow.spacing : 0)
            width: Math.min(360, Math.max(controls.implicitWidth, spotifyText.implicitWidth))
            height: parent.height

            HoverHandler { id: hoverHandler }

            Text {
                id: spotifyText
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                font.family: Theme.fontFamily
                font.pixelSize: 16
                font.weight: Font.Bold
                color: Qt.alpha(Theme.fg0, hoverHandler.hovered ? 0 : 1)
                Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
                elide: Text.ElideRight
                text: spotifyRow.displayedMetadata
                opacity: 1
            }

            Row {
                id: controls
                anchors.centerIn: parent
                spacing: 24
                width: childrenRect.width
                opacity: hoverHandler.hovered ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }

                Text {
                    text: "◁"
                    font.pixelSize: 14
                    color: prevMouse.pressed ? Theme.aqua : prevMouse.containsMouse ? Theme.fg0 : Theme.gray
                    Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
                    MouseArea { id: prevMouse; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NiriService.spotifyCommand("prev") }
                }
                Text {
                    text: spotifyRow.status === "Playing" ? "⏸" : "▶"
                    font.pixelSize: 14
                    color: playMouse.pressed ? Theme.aqua : playMouse.containsMouse ? Theme.fg0 : Theme.gray
                    Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
                    MouseArea { id: playMouse; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NiriService.spotifyCommand("play") }
                }
                Text {
                    text: "▷"
                    font.pixelSize: 14
                    color: nextMouse.pressed ? Theme.aqua : nextMouse.containsMouse ? Theme.fg0 : Theme.gray
                    Behavior on color { ColorAnimation { duration: Theme.durFast; easing.type: Theme.easeOut } }
                    MouseArea { id: nextMouse; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: NiriService.spotifyCommand("next") }
                }
            }
        }
    }
}
