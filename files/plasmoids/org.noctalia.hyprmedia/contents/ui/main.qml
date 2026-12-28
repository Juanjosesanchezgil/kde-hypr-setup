import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.mpris as Mpris

PlasmoidItem {
    id: root

    Mpris.Mpris2Model {
        id: mprisModel
    }

    readonly property var player: mprisModel.currentPlayer
    readonly property string trackText: (player && player.track) ? String(player.track) : ""
    readonly property string artistText: (player && player.artist) ? String(player.artist) : ""
    readonly property string albumText: (player && player.album) ? String(player.album) : ""
    readonly property string artUrl: (player && player.artUrl) ? String(player.artUrl) : ""
    readonly property string appName: (player && player.identity) ? String(player.identity) : "Multimedia"
    readonly property bool isPlaying: player !== null && player !== undefined &&
        player.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property bool isPaused: player !== null && player !== undefined &&
        player.playbackStatus === Mpris.PlaybackStatus.Paused
    readonly property bool hasPlayer: player !== null && player !== undefined &&
        (isPlaying || isPaused || trackText.length > 0)

    Plasmoid.status: hasPlayer ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    toolTipMainText: hasPlayer ? (trackText.length > 0 ? trackText : appName) : "Sin reproducción activa"
    toolTipSubText: artistText.length > 0 ? (artistText + " · " + appName) : appName

    function displayTitle() {
        if (trackText.length > 0) {
            return artistText.length > 0 ? (trackText + " · " + artistText) : trackText;
        }
        return appName;
    }

    compactRepresentation: Item {
        id: compactItem
        visible: root.hasPlayer
        readonly property int pillGap: 8
        readonly property int targetPillWidth: Math.min(230, Math.max(116, Math.ceil(mediaRow.implicitWidth) + 22))

        Layout.minimumWidth: root.hasPlayer ? (targetPillWidth + pillGap) : 0
        Layout.preferredWidth: root.hasPlayer ? (targetPillWidth + pillGap) : 0
        Layout.maximumWidth: root.hasPlayer ? (230 + pillGap) : 0
        Layout.fillHeight: true

        Rectangle {
            id: pillBg
            anchors.fill: parent
            anchors.leftMargin: compactItem.pillGap
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 10
            color: pillMouse.containsMouse || root.expanded ? "#f024181c" : "#e616161b"
            border.width: 1
            border.color: root.isPlaying || root.expanded ? "#d9384e" : "#bf34343f"

            MouseArea {
                id: pillMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor

                onClicked: function(mouse) {
                    if (mouse.button === Qt.MiddleButton) {
                        if (root.player && root.player.canControl) root.player.PlayPause();
                    } else {
                        root.expanded = !root.expanded;
                    }
                }

                property double lastWheelMs: 0

                onWheel: function(wheel) {
                    if (!root.player || !root.player.canControl) return;
                    var nowMs = Date.now();
                    if (nowMs - lastWheelMs < 350) return;
                    if (wheel.angleDelta.y > 0 && root.player.canGoPrevious) {
                        lastWheelMs = nowMs;
                        root.player.Previous();
                    } else if (wheel.angleDelta.y < 0 && root.player.canGoNext) {
                        lastWheelMs = nowMs;
                        root.player.Next();
                    }
                }
            }

            RowLayout {
                id: mediaRow
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 7

                MouseArea {
                    implicitWidth: 16
                    implicitHeight: 20
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.player && root.player.canControl) root.player.PlayPause();
                    }

                    PlasmaComponents.Label {
                        anchors.centerIn: parent
                        text: root.isPlaying ? "" : ""
                        font.family: "JetBrainsMono Nerd Font"
                        font.bold: true
                        font.pixelSize: 12
                        color: root.isPlaying ? "#e8586b" : "#9a9aa6"
                    }
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: root.displayTitle()
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.family: "JetBrainsMono Nerd Font"
                    font.bold: true
                    font.pixelSize: 12
                    color: root.isPlaying ? "#e6e6eb" : "#a6a6b4"
                }
            }
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 310
        Layout.preferredHeight: 162

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 64
                    radius: 8
                    color: "#1c1c22"
                    border.width: 1
                    border.color: Qt.rgba(217/255, 56/255, 78/255, 0.45)
                    clip: true

                    Image {
                        id: coverImage
                        anchors.fill: parent
                        source: root.artUrl
                        fillMode: Image.PreserveAspectCrop
                        visible: root.artUrl.length > 0 && status === Image.Ready
                    }

                    PlasmaComponents.Label {
                        anchors.centerIn: parent
                        visible: !coverImage.visible
                        text: ""
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 24
                        color: "#e8586b"
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: root.trackText.length > 0 ? root.trackText : root.appName
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.bold: true
                        font.pixelSize: 14
                        color: "#e6e6eb"
                    }

                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        visible: root.artistText.length > 0
                        text: root.artistText
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.pixelSize: 12
                        color: "#e8586b"
                    }

                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: root.albumText.length > 0 ? (root.albumText + " · " + root.appName) : root.appName
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.pixelSize: 11
                        color: "#7a7a88"
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(217/255, 56/255, 78/255, 0.30)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                PlasmaComponents.ToolButton {
                    enabled: Boolean(root.player && root.player.canGoPrevious)
                    text: "󰒮"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 16
                    onClicked: if (root.player) root.player.Previous()
                }

                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 32
                    radius: 8
                    color: "#d9384e"

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        enabled: Boolean(root.player && root.player.canControl)
                        onClicked: if (root.player) root.player.PlayPause()
                    }

                    PlasmaComponents.Label {
                        anchors.centerIn: parent
                        text: root.isPlaying ? "" : ""
                        font.family: "JetBrainsMono Nerd Font"
                        font.bold: true
                        font.pixelSize: 14
                        color: "#fafafa"
                    }
                }

                PlasmaComponents.ToolButton {
                    enabled: Boolean(root.player && root.player.canGoNext)
                    text: "󰒭"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 16
                    onClicked: if (root.player) root.player.Next()
                }

                Item { Layout.fillWidth: true }

                PlasmaComponents.ToolButton {
                    visible: Boolean(root.player && root.player.canRaise)
                    text: "󰏌"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 14
                    PlasmaComponents.ToolTip.text: "Abrir " + root.appName
                    PlasmaComponents.ToolTip.visible: hovered
                    onClicked: {
                        if (root.player) root.player.Raise();
                        root.expanded = false;
                    }
                }
            }
        }
    }
}
