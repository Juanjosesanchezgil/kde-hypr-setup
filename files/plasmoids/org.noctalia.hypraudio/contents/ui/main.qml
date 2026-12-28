import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.volume as PulseAudio

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation

    readonly property var sink: PulseAudio.PreferredDevice.sink
    readonly property var source: PulseAudio.PreferredDevice.source
    readonly property int normalVol: 65536

    property int volPct: sink ? Math.round((sink.volume / normalVol) * 100) : 0
    property bool volMuted: sink ? sink.muted : true
    property int micPct: source ? Math.round((source.volume / normalVol) * 100) : 0
    property bool micMuted: source ? source.muted : true

    function volIcon() {
        if (volMuted || volPct === 0) return "";
        if (volPct < 45) return "";
        return "";
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 196
        Layout.preferredWidth: 196
        Layout.fillHeight: true

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 10
            color: "#e616161b"
            border.width: 1
            border.color: "#bf34343f"
        }

        RowLayout {
            id: audioRow
            anchors.centerIn: parent
            spacing: 14

            MouseArea {
                Layout.minimumWidth: 80
                Layout.preferredWidth: 80
                implicitHeight: volLabel.implicitHeight
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.sink) root.sink.muted = !root.sink.muted;
                }
                onWheel: function(wheel) {
                    if (!root.sink) return;
                    var step = Math.round(root.normalVol * 0.05);
                    var next = root.sink.volume + (wheel.angleDelta.y > 0 ? step : -step);
                    if (next < 0) next = 0;
                    if (next > Math.round(root.normalVol * 1.25)) next = Math.round(root.normalVol * 1.25);
                    root.sink.volume = next;
                    if (root.sink.muted && wheel.angleDelta.y > 0) root.sink.muted = false;
                }

                PlasmaComponents.Label {
                    id: volLabel
                    anchors.centerIn: parent
                    text: root.volMuted ? "  Muted" : (root.volIcon() + "  " + root.volPct + "%")
                    font.family: "JetBrainsMono Nerd Font"
                    font.bold: true
                    font.pixelSize: 13
                    color: root.volMuted ? "#686876" : "#e6e6eb"
                }
            }

            MouseArea {
                Layout.minimumWidth: 80
                Layout.preferredWidth: 80
                implicitHeight: micLabel.implicitHeight
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.source) root.source.muted = !root.source.muted;
                }

                PlasmaComponents.Label {
                    id: micLabel
                    anchors.centerIn: parent
                    text: root.micMuted ? "  Muted" : ("  " + root.micPct + "%")
                    font.family: "JetBrainsMono Nerd Font"
                    font.bold: true
                    font.pixelSize: 13
                    color: root.micMuted ? "#686876" : "#e8586b"
                }
            }
        }
    }
}
