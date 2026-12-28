pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: root

    property bool ready: false

    Timer {
        interval: 800
        running: true
        repeat: false
        onTriggered: root.ready = true
    }

    KeyboardIndicator.KeyState {
        id: capsState
        key: Qt.Key_CapsLock
        onLockedChanged: {
            if (!root.ready) return;
            DBus.SessionBus.asyncCall({
                service: "org.kde.plasmashell",
                path: "/org/kde/osdService",
                iface: "org.kde.osdService",
                member: "showText",
                arguments: [
                    locked ? "input-caps-on" : "input-caps-off",
                    locked ? "Bloq Mayús activado" : "Bloq Mayús desactivado"
                ]
            });
        }
    }

    readonly property bool capsLocked: capsState.locked

    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    Plasmoid.icon: capsLocked ? "input-caps-on" : "input-caps-off"
    toolTipMainText: capsLocked ? "Bloq Mayús: ACTIVADO" : "Bloq Mayús: desactivado"
    toolTipSubText: "Haz clic para alternar"

    compactRepresentation: Item {
        id: compactRoot

        MouseArea {
            id: compactMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: capsState.lock(!capsState.locked)
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.max(18, Math.min(parent.width - 2, 22))
            height: Math.max(16, Math.min(parent.height - 2, 20))
            radius: 5
            color: root.capsLocked
                ? "#d9384e"
                : (compactMouse.containsMouse ? "#2a2a33" : "#1c1c22")
            border.width: 1
            border.color: root.capsLocked
                ? "#ff6b7f"
                : (compactMouse.containsMouse ? "#9a9aa6" : "#686876")

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: "A"
                font.family: "JetBrainsMono Nerd Font"
                font.bold: true
                font.pixelSize: 11
                color: root.capsLocked ? "#fafafa" : "#a6a6b4"
            }
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 220
        Layout.preferredHeight: 84

        RowLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 7
                color: root.capsLocked ? "#d9384e" : "#1e1e25"
                border.width: 1
                border.color: root.capsLocked ? "#ff6b7f" : "#686876"

                PlasmaComponents.Label {
                    anchors.centerIn: parent
                    text: "A"
                    font.family: "JetBrainsMono Nerd Font"
                    font.bold: true
                    font.pixelSize: 15
                    color: root.capsLocked ? "#fafafa" : "#a6a6b4"
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                PlasmaComponents.Label {
                    text: "Bloq Mayús"
                    font.bold: true
                    font.pixelSize: 13
                    color: "#e6e6eb"
                }

                PlasmaComponents.Label {
                    text: root.capsLocked ? "Activado" : "Desactivado"
                    font.pixelSize: 12
                    color: root.capsLocked ? "#e8586b" : "#9a9aa6"
                }
            }

            PlasmaComponents.Button {
                text: root.capsLocked ? "Off" : "On"
                onClicked: capsState.lock(!capsState.locked)
            }
        }
    }
}
