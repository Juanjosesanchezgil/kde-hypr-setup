import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents

PlasmoidItem {
    id: root

    toolTipMainText: ""
    toolTipSubText: ""

    property date now: new Date()
    property int viewYear: now.getFullYear()
    property int viewMonth: now.getMonth()

    readonly property var dayNames: ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
    readonly property var monthNames: ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
    readonly property var fullMonths: ["Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"]

    function pad2(n) { return n < 10 ? "0" + n : "" + n; }

    function formatClock(d) {
        return pad2(d.getHours()) + ":" + pad2(d.getMinutes()) + "  " +
               dayNames[d.getDay()] + ", " + d.getDate() + " " + monthNames[d.getMonth()];
    }

    function syncClock() {
        var d = new Date();
        root.now = d;
        var msToNextMin = (60 - d.getSeconds()) * 1000 - d.getMilliseconds() + 150;
        if (msToNextMin < 250) msToNextMin = 1000;
        else if (msToNextMin > 60200) msToNextMin = 60000;
        clockTimer.interval = msToNextMin;
        clockTimer.restart();
    }

    Timer {
        id: clockTimer
        interval: 1000
        running: false
        repeat: false
        onTriggered: root.syncClock()
    }

    Component.onCompleted: syncClock()

    onExpandedChanged: {
        if (expanded) {
            syncClock();
            viewYear = now.getFullYear();
            viewMonth = now.getMonth();
        }
    }

    compactRepresentation: MouseArea {
        Layout.minimumWidth: clockLabel.implicitWidth + 24
        Layout.preferredWidth: clockLabel.implicitWidth + 24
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

        PlasmaComponents.Label {
            id: clockLabel
            anchors.centerIn: parent
            text: root.formatClock(root.now)
            font.family: "JetBrainsMono Nerd Font"
            font.bold: true
            font.pixelSize: 13
            color: "#e6e6eb"
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 290
        Layout.preferredHeight: 280

        function daysInMonth(y, m) { return new Date(y, m + 1, 0).getDate(); }
        function firstWeekdayMon(y, m) {
            var d = new Date(y, m, 1).getDay();
            return d === 0 ? 6 : d - 1;
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true

                PlasmaComponents.ToolButton {
                    text: "‹"
                    onClicked: {
                        if (root.viewMonth === 0) { root.viewMonth = 11; root.viewYear--; }
                        else root.viewMonth--;
                    }
                }

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.fullMonths[root.viewMonth] + " " + root.viewYear
                    font.family: "JetBrainsMono Nerd Font"
                    font.bold: true
                    font.pixelSize: 14
                    color: "#e8586b"
                }

                PlasmaComponents.ToolButton {
                    text: "›"
                    onClicked: {
                        if (root.viewMonth === 11) { root.viewMonth = 0; root.viewYear++; }
                        else root.viewMonth++;
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 7
                rowSpacing: 4
                columnSpacing: 4

                Repeater {
                    model: ["L", "M", "X", "J", "V", "S", "D"]
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        font.family: "JetBrainsMono Nerd Font"
                        font.bold: true
                        font.pixelSize: 11
                        color: "#9a9aa6"
                    }
                }

                Repeater {
                    model: 42
                    delegate: Rectangle {
                        property int offset: firstWeekdayMon(root.viewYear, root.viewMonth)
                        property int total: daysInMonth(root.viewYear, root.viewMonth)
                        property int dayNum: index - offset + 1
                        property bool valid: dayNum >= 1 && dayNum <= total
                        property bool isToday: valid &&
                            dayNum === root.now.getDate() &&
                            root.viewMonth === root.now.getMonth() &&
                            root.viewYear === root.now.getFullYear()

                        Layout.fillWidth: true
                        implicitHeight: 26
                        radius: 6
                        color: isToday ? "#d9384e" : "transparent"

                        PlasmaComponents.Label {
                            anchors.centerIn: parent
                            text: valid ? dayNum : ""
                            font.family: "JetBrainsMono Nerd Font"
                            font.bold: isToday
                            font.pixelSize: 12
                            color: isToday ? "#fafafa" : "#e6e6eb"
                        }
                    }
                }
            }
        }
    }
}
