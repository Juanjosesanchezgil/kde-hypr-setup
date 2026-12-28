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
    property var dailyForecast: []

    readonly property var shortDays: ["Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb"]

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

    function formatDayLabel(isoDate, idx) {
        if (idx === 0) return "Hoy";
        if (idx === 1) return "Mañana";
        var parts = String(isoDate).split("-");
        if (parts.length !== 3) return String(isoDate);
        var d = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
        return shortDays[d.getDay()] + " " + d.getDate();
    }

    function fetchWeatherFor(lat, lon, cityName) {
        var req = new XMLHttpRequest();
        var url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat +
                  "&longitude=" + lon +
                  "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day" +
                  "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max" +
                  "&timezone=auto&forecast_days=5";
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
                    var daily = data.daily;
                    if (daily && daily.time && daily.weather_code && daily.temperature_2m_max && daily.temperature_2m_min) {
                        var list = [];
                        for (var i = 0; i < daily.time.length; i++) {
                            var dw = mapWmo(Number(daily.weather_code[i]), true);
                            var rain = (daily.precipitation_probability_max && daily.precipitation_probability_max[i] !== null && daily.precipitation_probability_max[i] !== undefined)
                                ? Math.round(Number(daily.precipitation_probability_max[i]))
                                : 0;
                            list.push({
                                dayLabel: formatDayLabel(daily.time[i], i),
                                icon: dw.icon,
                                iconColor: dw.color,
                                cond: dw.text,
                                tMin: Math.round(Number(daily.temperature_2m_min[i])) + "°",
                                tMax: Math.round(Number(daily.temperature_2m_max[i])) + "°",
                                rainPct: rain
                            });
                        }
                        root.dailyForecast = list;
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
        Layout.preferredWidth: 300
        Layout.preferredHeight: root.dailyForecast.length > 0 ? 378 : 195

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
                Layout.preferredHeight: 1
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

            Rectangle {
                visible: root.dailyForecast.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(217/255, 56/255, 78/255, 0.30)
            }

            PlasmaComponents.Label {
                visible: root.dailyForecast.length > 0
                text: "Próximos días"
                font.bold: true
                font.pixelSize: 12
                color: "#e8586b"
            }

            ColumnLayout {
                visible: root.dailyForecast.length > 0
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: root.dailyForecast

                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 6
                        color: index === 0
                            ? Qt.rgba(217/255, 56/255, 78/255, 0.14)
                            : Qt.rgba(36/255, 36/255, 42/255, 0.55)
                        border.width: 1
                        border.color: index === 0
                            ? Qt.rgba(217/255, 56/255, 78/255, 0.35)
                            : Qt.rgba(72/255, 72/255, 84/255, 0.30)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            PlasmaComponents.Label {
                                Layout.preferredWidth: 58
                                text: modelData.dayLabel
                                font.bold: index === 0
                                font.pixelSize: 12
                                color: index === 0 ? "#fafafa" : "#d4d4df"
                            }

                            PlasmaComponents.Label {
                                Layout.preferredWidth: 20
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData.icon
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                color: modelData.iconColor
                            }

                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                text: modelData.rainPct >= 20
                                    ? (modelData.cond + " · " + modelData.rainPct + "%")
                                    : modelData.cond
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font.pixelSize: 11
                                color: "#9a9aa6"
                            }

                            PlasmaComponents.Label {
                                text: modelData.tMin + " / " + modelData.tMax
                                font.family: "JetBrainsMono Nerd Font"
                                font.bold: true
                                font.pixelSize: 12
                                color: "#e6e6eb"
                            }
                        }
                    }
                }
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
