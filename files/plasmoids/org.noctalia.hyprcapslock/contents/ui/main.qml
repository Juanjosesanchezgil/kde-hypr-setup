import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation

    KeyboardIndicator.KeyState {
        id: capsState
        key: Qt.Key_CapsLock
    }

    readonly property bool capsLocked: capsState.locked

    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: capsLocked ? "Bloq Mayús: ACTIVADO" : "Bloq Mayús: desactivado"
    toolTipSubText: "Haz clic para alternar"

    compactRepresentation: MouseArea {
        id: compactMouse
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        implicitWidth: 22
        implicitHeight: 22
        Layout.minimumWidth: 22
        Layout.preferredWidth: 22
        Layout.minimumHeight: 22
        Layout.preferredHeight: 22

        onClicked: capsState.lock(!capsState.locked)

        Rectangle {
            anchors.centerIn: parent
            width: 19
            height: 18
            radius: 5
            color: root.capsLocked
                ? "#d9384e"
                : (compactMouse.containsMouse ? "#2a2a33" : "transparent")
            border.width: 1.2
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
                color: root.capsLocked ? "#fafafa" : "#8a8a98"
            }
        }
    }
}
