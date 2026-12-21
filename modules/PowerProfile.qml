import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQml.Models
import Quickshell
import Quickshell.Services.UPower
import "../styles"

Text {
    id: profileText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize - 4
    height: Theme.fontSize + 4
    verticalAlignment: Text.AlignBottom
    color: profilePopup.visible ? Theme.orange : Theme.fg0

    readonly property var profiles: [
        { value: PowerProfile.PowerSaver, label: "Power Saver", shortLabel: "Eco", icon: "" },
        { value: PowerProfile.Balanced, label: "Balanced", shortLabel: "Balanced", icon: "" }
    ].concat(PowerProfiles.hasPerformanceProfile
        ? [{ value: PowerProfile.Performance, label: "Performance", shortLabel: "Performance", icon: "" }]
        : [])
    readonly property var activeProfile: profiles.find(profile => profile.value === PowerProfiles.profile)

    text: activeProfile ? activeProfile.icon + "  " + activeProfile.shortLabel : "  Balanced"

    PopupWindow {
        id: profilePopup
        visible: false
        grabFocus: true
        color: Theme.bg1
        implicitWidth: 180
        implicitHeight: profileMenu.implicitHeight
        anchor.item: profileText
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        anchor.margins.top: 6
        onVisibleChanged: {
            if (visible) profileMenu.open()
            else profileMenu.close()
        }

        // Qt forwards presses on other windows of this client (the bar) to the open popup and
        // swallows them, so the bar button never sees a second click. Close on that press instead.
        HoverHandler { id: popupHover; parent: profileMenu.Overlay.overlay ?? profilePopup.contentItem; enabled: profilePopup.visible }

        Basic.Menu {
            id: profileMenu
            popupType: Popup.Item
            parent: profilePopup.contentItem
            x: 0
            y: 0
            width: profilePopup.width
            padding: 6
            spacing: 0
            onClosed: profilePopup.visible = false
            Overlay.onPressed: if (!popupHover.hovered) Qt.callLater(() => profilePopup.visible = false)

            background: Rectangle { color: Theme.bg1 }

            Instantiator {
                model: profileText.profiles

                delegate: Basic.MenuItem {
                    id: profileItem
                    required property var modelData
                    implicitHeight: 28
                    leftPadding: 24
                    rightPadding: 8
                    text: modelData.icon + "  " + modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 4
                    checked: PowerProfiles.profile === modelData.value

                    indicator: Text {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: profileItem.checked ? "" : ""
                        color: Theme.orange
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 4
                    }

                    contentItem: Text {
                        text: profileItem.text
                        font: profileItem.font
                        color: profileItem.checked ? Theme.orange
                            : profileItem.highlighted ? Theme.fg0 : Theme.gray
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    background: Item {}

                    onTriggered: PowerProfiles.profile = modelData.value
                }

                onObjectAdded: (index, object) => profileMenu.insertItem(index, object)
                onObjectRemoved: (index, object) => profileMenu.removeItem(object)
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: profilePopup.visible = !profilePopup.visible
    }
}
