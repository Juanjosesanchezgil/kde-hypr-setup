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
    property var cachedLat: null
    property var cachedLon: null
    property string cachedCity: ""
    property double lastGeoMs: 0
    property var activeLocReq: null
    property var activeWeatherReq: null

    readonly property var shortDays: ["Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb"]

    ListModel {
        id: forecastModel
    }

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
        let parts = String(isoDate).split("-");
        if (parts.length !== 3) return String(isoDate);
        let d = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
        return shortDays[d.getDay()] + " " + d.getDate();
    }

    function fetchWeatherFor(lat, lon, cityName) {
        if (activeWeatherReq) {
            try { activeWeatherReq.abort(); } catch (e) {}
        }
        let req = new XMLHttpRequest();
        activeWeatherReq = req;
        let url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat +
                  "&longitude=" + lon +
                  "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day" +
                  "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max" +
                  "&timezone=auto&forecast_days=5";
        req.onreadystatechange = function() {
            if (req.readyState !== XMLHttpRequest.DONE) return;
            if (activeWeatherReq === req) activeWeatherReq = null;
            if (req.status === 200) {
                try {
                    let data = JSON.parse(req.responseText);
                    let cur = data.current;
                    if (cur) {
                        let w = mapWmo(Number(cur.weather_code), Number(cur.is_day) === 1);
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
                    let daily = data.daily;
                    if (daily && daily.time && daily.weather_code && daily.temperature_2m_max && daily.temperature_2m_min) {
                        forecastModel.clear();
                        let count = Math.min(5, daily.time.length);
                        for (let i = 0; i < count; i++) {
                            let dw = mapWmo(Number(daily.weather_code[i]), true);
                            let rain = (daily.precipitation_probability_max && daily.precipitation_probability_max[i] !== null && daily.precipitation_probability_max[i] !== undefined)
                                ? Math.round(Number(daily.precipitation_probability_max[i]))
                                : 0;
                            forecastModel.append({
                                dayLabel: formatDayLabel(daily.time[i], i),
                                icon: dw.icon,
                                iconColor: dw.color,
                                cond: dw.text,
                                tMin: Math.round(Number(daily.temperature_2m_min[i])) + "°",
                                tMax: Math.round(Number(daily.temperature_2m_max[i])) + "°",
                                rainPct: rain
                            });
                        }
                    }
                } catch (e) {
                    if (!root.loaded) root.condText = "Error al leer datos";
                }
            } else if (req.status !== 0 && !root.loaded) {
                root.condText = "Sin conexión al servicio";
            }
        };
        req.open("GET", url);
        req.send();
    }

    function refreshWeather(forceGeo) {
        let nowMs = Date.now();
        let geoFresh = cachedLat !== null && cachedLon !== null && (nowMs - lastGeoMs) < 21600000;
        if (!forceGeo && geoFresh) {
            fetchWeatherFor(cachedLat, cachedLon, cachedCity);
            return;
        }
        if (activeLocReq) {
            try { activeLocReq.abort(); } catch (e) {}
        }
        let req = new XMLHttpRequest();
        activeLocReq = req;
        req.onreadystatechange = function() {
            if (req.readyState !== XMLHttpRequest.DONE) return;
            if (activeLocReq === req) activeLocReq = null;
            if (req.status === 200) {
                try {
                    let loc = JSON.parse(req.responseText);
                    if (loc && loc.success !== false && loc.latitude !== undefined && loc.longitude !== undefined) {
                        root.cachedLat = loc.latitude;
                        root.cachedLon = loc.longitude;
                        root.cachedCity = loc.city || "";
                        root.lastGeoMs = Date.now();
                        fetchWeatherFor(loc.latitude, loc.longitude, root.cachedCity);
                    } else if (root.cachedLat !== null && root.cachedLon !== null) {
                        fetchWeatherFor(root.cachedLat, root.cachedLon, root.cachedCity);
                    } else if (!root.loaded) {
                        root.condText = "Ubicación no disponible";
                    }
                } catch (e) {
                    if (!root.loaded) root.condText = "Error de geolocalización";
                }
            } else if (req.status !== 0) {
                if (root.cachedLat !== null && root.cachedLon !== null) {
                    fetchWeatherFor(root.cachedLat, root.cachedLon, root.cachedCity);
                } else if (!root.loaded) {
                    root.condText = "Sin conexión";
                }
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
        Layout.minimumWidth: 315
        Layout.preferredWidth: 315
        Layout.minimumHeight: 425
        Layout.preferredHeight: 425
        implicitWidth: 315
        implicitHeight: 425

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
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(217/255, 56/255, 78/255, 0.30)
            }

            PlasmaComponents.Label {
                text: "Próximos días"
                font.bold: true
                font.pixelSize: 12
                color: "#e8586b"
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 5

                PlasmaComponents.Label {
                    visible: forecastModel.count === 0
                    text: "Cargando previsión…"
                    font.pixelSize: 12
                    color: "#7a7a88"
                }

                Repeater {
                    model: forecastModel

                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.minimumHeight: 30
                        Layout.preferredHeight: 30
                        implicitHeight: 30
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
                                Layout.preferredWidth: 62
                                text: model.dayLabel
                                font.bold: index === 0
                                font.pixelSize: 12
                                color: index === 0 ? "#fafafa" : "#d4d4df"
                            }

                            PlasmaComponents.Label {
                                Layout.preferredWidth: 20
                                horizontalAlignment: Text.AlignHCenter
                                text: model.icon
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                color: model.iconColor
                            }

                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                text: model.rainPct >= 20
                                    ? (model.cond + " · " + model.rainPct + "%")
                                    : model.cond
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font.pixelSize: 11
                                color: "#9a9aa6"
                            }

                            PlasmaComponents.Label {
                                text: model.tMin + " / " + model.tMax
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
                text: "Actualizar"
                onClicked: root.refreshWeather(true)
            }
        }
    }
}
