import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.battery as Battery
import org.kde.plasma.private.batterymonitor as BatteryMonitor

PlasmoidItem {
    id: root

    Battery.BatteryControlModel {
        id: batteryModel
    }

    BatteryMonitor.PowerProfilesControl {
        id: powerProfiles
    }

    readonly property bool hasBattery: batteryModel.hasBatteries
    readonly property int pct: batteryModel.percent
    readonly property bool isCharging: batteryModel.state === Battery.BatteryControlModel.Charging
    readonly property bool isFull: batteryModel.state === Battery.BatteryControlModel.FullyCharged
    readonly property bool isPlugged: batteryModel.pluggedIn
    readonly property string activeProfile: powerProfiles.activeProfile || "balanced"
    readonly property var availableProfiles: powerProfiles.profiles || []
    readonly property bool hasProfiles: powerProfiles.isPowerProfileDaemonInstalled && availableProfiles.length > 0

    Plasmoid.status: hasBattery ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    toolTipMainText: hasBattery ? ("Batería · " + pct + "%") : "Sin batería"
    toolTipSubText: stateLabel() + (hasProfiles ? (" · " + profileLabel(activeProfile)) : "")

    function batteryIcon() {
        if (isCharging) return "󰂄";
        if (isFull || pct >= 95) return "󰁹";
        if (pct >= 80) return "󰂁";
        if (pct >= 60) return "󰁿";
        if (pct >= 40) return "󰁽";
        if (pct >= 20) return "󰁻";
        return "󰂃";
    }

    function batteryColor() {
        if (isCharging || isFull) return "#9ece9e";
        if (pct <= 20) return "#d9384e";
        if (pct <= 35) return "#e8c28a";
        return "#e6e6eb";
    }

    function profileIcon(p) {
        if (p === "power-saver") return "󰌪";
        if (p === "performance") return "󰓅";
        return "󰾅";
    }

    function profileLabel(p) {
        if (p === "power-saver") return "Ahorro";
        if (p === "performance") return "Rendimiento";
        return "Equilibrado";
    }

    function stateLabel() {
        if (isCharging) return "Cargando";
        if (isFull) return "Carga completa";
        if (isPlugged) return "Conectada a corriente";
        return "Usando batería";
    }

    function formatRemaining(msec) {
        if (!msec || msec <= 0) return "";
        var totalMin = Math.round(msec / 60000);
        if (totalMin <= 0) return "";
        var h = Math.floor(totalMin / 60);
        var m = totalMin % 60;
        if (h > 0) return h + " h " + (m < 10 ? "0" + m : m) + " min";
        return m + " min";
    }

    compactRepresentation: MouseArea {
        id: compactMouse
        visible: root.hasBattery
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Layout.minimumWidth: root.hasBattery ? (root.hasProfiles ? 98 : 76) : 0
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: root.hasBattery ? 110 : 0
        Layout.fillHeight: true

        onClicked: root.expanded = !root.expanded

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 10
            color: compactMouse.containsMouse || root.expanded ? "#f024181c" : "#e616161b"
            border.width: 1
            border.color: (root.pct <= 20 && !root.isCharging) || root.expanded
                ? "#d9384e"
                : "#bf34343f"
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: 6

            PlasmaComponents.Label {
                text: root.batteryIcon() + " " + root.pct + "%"
                font.family: "JetBrainsMono Nerd Font"
                font.bold: true
                font.pixelSize: 13
                color: root.batteryColor()
            }

            PlasmaComponents.Label {
                visible: root.hasProfiles
                text: root.profileIcon(root.activeProfile)
                font.family: "JetBrainsMono Nerd Font"
                font.bold: true
                font.pixelSize: 13
                color: root.activeProfile === "performance"
                    ? "#e8586b"
                    : (root.activeProfile === "power-saver" ? "#9ece9e" : "#9a9aa6")
            }
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 278
        Layout.preferredHeight: root.hasProfiles ? 198 : 112

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                PlasmaComponents.Label {
                    text: root.batteryIcon()
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 26
                    color: root.batteryColor()
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    PlasmaComponents.Label {
                        text: root.stateLabel()
                        font.bold: true
                        font.pixelSize: 14
                        color: "#e6e6eb"
                    }

                    PlasmaComponents.Label {
                        readonly property string rem: root.formatRemaining(batteryModel.smoothedRemainingMsec)
                        visible: rem.length > 0
                        text: (root.isCharging ? "Completa en " : "Restante: ") + rem
                        font.pixelSize: 12
                        color: "#9a9aa6"
                    }
                }

                PlasmaComponents.Label {
                    text: root.pct + "%"
                    font.family: "JetBrainsMono Nerd Font"
                    font.bold: true
                    font.pixelSize: 20
                    color: root.batteryColor()
                }
            }

            // Barra visual de nivel
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                radius: 3
                color: "#2a2a33"

                Rectangle {
                    width: parent.width * Math.max(0, Math.min(100, root.pct)) / 100
                    height: parent.height
                    radius: 3
                    color: root.batteryColor()
                    Behavior on width { NumberAnimation { duration: 200 } }
                }
            }

            Rectangle {
                visible: root.hasProfiles
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(217/255, 56/255, 78/255, 0.30)
            }

            ColumnLayout {
                visible: root.hasProfiles
                Layout.fillWidth: true
                spacing: 6

                PlasmaComponents.Label {
                    text: "Perfil de energía"
                    font.bold: true
                    font.pixelSize: 12
                    color: "#e8586b"
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.availableProfiles

                        delegate: Rectangle {
                            readonly property bool isActive: modelData === root.activeProfile
                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: 7
                            color: isActive ? "#d9384e" : (profMouse.containsMouse ? "#2c2c35" : "#1e1e25")
                            border.width: 1
                            border.color: isActive ? "#e8586b" : "#34343f"

                            MouseArea {
                                id: profMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: powerProfiles.setProfile(modelData)
                            }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 0

                                PlasmaComponents.Label {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.profileIcon(modelData) + " " + root.profileLabel(modelData)
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.bold: true
                                    font.pixelSize: 11
                                    color: isActive ? "#fafafa" : "#d4d4df"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
