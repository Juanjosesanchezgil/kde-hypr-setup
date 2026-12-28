import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.ksysguard.sensors as Sensors

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation

    Sensors.Sensor {
        id: cpuSensor
        sensorId: "cpu/all/usage"
        enabled: true
    }

    Sensors.Sensor {
        id: ramSensor
        sensorId: "memory/physical/usedPercent"
        enabled: true
    }

    Sensors.Sensor {
        id: tempAvg
        sensorId: "cpu/all/averageTemperature"
        enabled: true
    }

    Sensors.Sensor {
        id: tempMax
        sensorId: "cpu/all/maximumTemperature"
        enabled: true
    }

    Sensors.Sensor {
        id: tempCpu0
        sensorId: "cpu/cpu0/temperature"
        enabled: true
    }

    function validTemp(v) {
        var n = Number(v);
        return v !== undefined && v !== null && !isNaN(n) && n > 0 && n < 150 ? Math.round(n) : -1;
    }

    property int cpuPct: cpuSensor.value !== undefined && !isNaN(Number(cpuSensor.value))
        ? Math.round(Number(cpuSensor.value)) : 0
    property int ramPct: ramSensor.value !== undefined && !isNaN(Number(ramSensor.value))
        ? Math.round(Number(ramSensor.value)) : 0
    property int cpuTemp: {
        var t = validTemp(tempAvg.value);
        if (t > 0) return t;
        t = validTemp(tempMax.value);
        if (t > 0) return t;
        return validTemp(tempCpu0.value);
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 252
        Layout.preferredWidth: 252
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
            id: hwRow
            anchors.centerIn: parent
            spacing: 16

            PlasmaComponents.Label {
                Layout.minimumWidth: 68
                horizontalAlignment: Text.AlignHCenter
                text: (root.cpuTemp >= 80 ? "  " : "  ") + (root.cpuTemp > 0 ? (root.cpuTemp + "°C") : "--°C")
                font.family: "JetBrainsMono Nerd Font"
                font.bold: true
                font.pixelSize: 13
                color: root.cpuTemp <= 0
                    ? "#7a7a88"
                    : (root.cpuTemp >= 82 ? "#d9384e" : (root.cpuTemp >= 70 ? "#f07167" : "#e6e6eb"))
            }

            PlasmaComponents.Label {
                Layout.minimumWidth: 62
                horizontalAlignment: Text.AlignHCenter
                text: "  " + root.cpuPct + "%"
                font.family: "JetBrainsMono Nerd Font"
                font.bold: true
                font.pixelSize: 13
                color: root.cpuPct >= 85 ? "#d9384e" : "#e8586b"
            }

            PlasmaComponents.Label {
                Layout.minimumWidth: 62
                horizontalAlignment: Text.AlignHCenter
                text: "  " + root.ramPct + "%"
                font.family: "JetBrainsMono Nerd Font"
                font.bold: true
                font.pixelSize: 13
                color: root.ramPct >= 85 ? "#d9384e" : "#c8c8d4"
            }
        }
    }
}
