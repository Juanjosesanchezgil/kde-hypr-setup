import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents

PlasmoidItem {
    id: root

    property string city: ""
    property string tempText: "--°C"
    property string feelsText: "--°C"
    property string humidityText: "--%"
    property string windText: "-- km/h"
    property string condText: "Cargando…"
    property string iconGlyph: ""
    property string iconColor: "#9a9aa6"
    property bool loaded: false

    toolTipMainText: city.length > 0 ? (city + " · " + tempText) : "Tiempo actual"
    toolTipSubText: condText

    function mapWmo(code, isDay) {
        if (code === 0) return { icon: isDay ? "" : "", text: "Despejado", color: isDay ? "#e8c28a" : "#e6e6eb" };
        if (code === 1 || code === 2) return { icon: isDay ? "" : "", text: "Poco nuboso", color: "#d4d4df" };
        if (code === 3) return { icon: "", text: "Nublado", color: "#a6a6b4" };
        if (code === 45 || code === 48) return { icon: "", text: "Niebla", color: "#9a9aa6" };
        if (code >= 51 && code <= 57) return { icon: "", text: "Llovizna", color: "#9aa8c7" };
        if ((code >= 61 && code <= 67) || (code >= 80 && code <= 82)) return { icon: "", text: "Lluvia", color: "#9aa8c7" };
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return { icon: "", text: "Nieve", color: "#fafafa" };
        if (code >= 95) return { icon: "", text: "Tormenta", color: "#e8586b" };
        return { icon: "", text: "Variable", color: "#c8c8d4" };
    }

    function fetchWeatherFor(lat, lon, cityName) {
        var req = new XMLHttpRequest();
        var url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat +
                  "&longitude=" + lon +
                  "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day";
        req.onreadystatechange = function() {
            if (req.readyState !== XMLHttpRequest.DONE) return;
            if (req.status === 200) {
                try {
                    var data = JSON.parse(req.responseText);
                    var cur = data.current;
                    if (cur) {
                        var w = mapWmo(Number(cur.weather_code), Number(cur.is_day) === 1);
                        root.city = cityName || root.city;
                        root.tempText = Math.round(Number(cur.temperature_2m)) + "°C";
                        root.feelsText = Math.round(Number(cur.apparent_temperature)) + "°C";
                        root.humidityText = Math.round(Number(cur.relative_humidity_2m)) + "%";
                        root.windText = Math.round(Number(cur.wind_speed_10m)) + " km/h";
                        root.iconGlyph = w.icon;
                        root.condText = w.text;
                        root.iconColor = w.color;
                        root.loaded = true;
                        retryTimer.stop();
                    }
                } catch (e) {}
            }
        };
        req.open("GET", url);
        req.send();
    }

    function refreshWeather() {
        var req = new XMLHttpRequest();
        req.onreadystatechange = function() {
            if (req.readyState !== XMLHttpRequest.DONE) return;
            if (req.status === 200) {
                try {
                    var loc = JSON.parse(req.responseText);
                    if (loc && loc.latitude !== undefined && loc.longitude !== undefined) {
                        fetchWeatherFor(loc.latitude, loc.longitude, loc.city || "");
                    }
                } catch (e) {}
            }
        };
        req.open("GET", "https://ipwho.is/");
        req.send();
    }

    // Reintento rápido al arrancar por si la red tarda unos segundos en conectar
    Timer {
        id: retryTimer
        property int tries: 0
        interval: 12000
        running: true
        repeat: true
        onTriggered: {
            tries++;
            if (root.loaded || tries >= 5) { stop(); return; }
            root.refreshWeather();
        }
    }

    // Actualización periódica ligera cada 20 minutos
    Timer {
        interval: 1200000
        running: true
        repeat: true
        onTriggered: root.refreshWeather()
    }

    Component.onCompleted: refreshWeather()

    compactRepresentation: MouseArea {
        Layout.minimumWidth: 88
        Layout.preferredWidth: 88
        Layout.fillHeight: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.expanded = !root.expanded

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
            anchors.centerIn: parent
            spacing: 7

            PlasmaComponents.Label {
                text: root.iconGlyph
                font.family: "JetBrainsMono Nerd Font"
                font.bold: true
                font.pixelSize: 14
                color: root.iconColor
            }

            PlasmaComponents.Label {
                text: root.tempText
                font.family: "JetBrainsMono Nerd Font"
                font.bold: true
                font.pixelSize: 13
                color: "#e6e6eb"
            }
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 260
        Layout.preferredHeight: 195

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            RowLayout {
                Layout.fillWidth: true

                PlasmaComponents.Label {
                    text: root.iconGlyph
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 26
                    color: root.iconColor
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    PlasmaComponents.Label {
                        text: root.city.length > 0 ? root.city : "Ubicación actual"
                        font.bold: true
                        font.pixelSize: 14
                        color: "#e8586b"
                    }

                    PlasmaComponents.Label {
                        text: root.condText
                        font.pixelSize: 12
                        color: "#9a9aa6"
                    }
                }

                PlasmaComponents.Label {
                    text: root.tempText
                    font.family: "JetBrainsMono Nerd Font"
                    font.bold: true
                    font.pixelSize: 20
                    color: "#e6e6eb"
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.rgba(217/255, 56/255, 78/255, 0.30)
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 4
                columnSpacing: 12

                PlasmaComponents.Label { text: "Sensación térmica"; font.pixelSize: 12; color: "#9a9aa6" }
                PlasmaComponents.Label { text: root.feelsText; font.family: "JetBrainsMono Nerd Font"; font.bold: true; font.pixelSize: 12; color: "#e6e6eb"; Layout.alignment: Qt.AlignRight }

                PlasmaComponents.Label { text: "Humedad"; font.pixelSize: 12; color: "#9a9aa6" }
                PlasmaComponents.Label { text: root.humidityText; font.family: "JetBrainsMono Nerd Font"; font.bold: true; font.pixelSize: 12; color: "#e6e6eb"; Layout.alignment: Qt.AlignRight }

                PlasmaComponents.Label { text: "Viento"; font.pixelSize: 12; color: "#9a9aa6" }
                PlasmaComponents.Label { text: root.windText; font.family: "JetBrainsMono Nerd Font"; font.bold: true; font.pixelSize: 12; color: "#e6e6eb"; Layout.alignment: Qt.AlignRight }
            }

            PlasmaComponents.Button {
                Layout.alignment: Qt.AlignRight
                Layout.topMargin: 2
                text: "Actualizar"
                onClicked: root.refreshWeather()
            }
        }
    }
}
