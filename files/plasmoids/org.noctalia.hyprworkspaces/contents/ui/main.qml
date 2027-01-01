import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.taskmanager as TaskManager
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation

    TaskManager.VirtualDesktopInfo {
        id: virtualDesktopInfo
    }

    property int screenDesktopRev: 0

    Connections {
        target: virtualDesktopInfo
        function onCurrentDesktopChanged() { root.screenDesktopRev++; }
        function onCurrentDesktopForScreenChanged(screenName) { root.screenDesktopRev++; }
    }

    readonly property var activeDesktopId: {
        var _rev = root.screenDesktopRev;
        if (typeof virtualDesktopInfo.currentDesktopByScreenName === "function" && Screen && Screen.name) {
            var byScreen = virtualDesktopInfo.currentDesktopByScreenName(Screen.name);
            if (byScreen) return byScreen;
        }
        return virtualDesktopInfo.currentDesktop;
    }

    TaskManager.TasksModel {
        id: allTasks
        filterByVirtualDesktop: false
        filterByScreen: Boolean(Plasmoid.containment && Plasmoid.containment.screenGeometry.width > 0)
        screenGeometry: Plasmoid.containment ? Plasmoid.containment.screenGeometry : Qt.rect(0, 0, 0, 0)
        filterByActivity: true
        groupMode: TaskManager.TasksModel.GroupDisabled
    }

    property var occupiedMap: ({})

    function refreshOccupied() {
        var map = {};
        for (var i = 0; i < allTasks.count; i++) {
            var idx = allTasks.index(i, 0);
            var skip = allTasks.data(idx, TaskManager.AbstractTasksModel.SkipTaskbar);
            if (skip) continue;
            var desktops = allTasks.data(idx, TaskManager.AbstractTasksModel.VirtualDesktops);
            if (desktops && desktops.length > 0) {
                for (var j = 0; j < desktops.length; j++) {
                    map[String(desktops[j])] = true;
                }
            }
        }
        occupiedMap = map;
    }

    Timer {
        id: occupiedDebounce
        interval: 80
        repeat: false
        onTriggered: root.refreshOccupied()
    }

    Connections {
        target: allTasks
        function onDataChanged() { occupiedDebounce.restart(); }
        function onRowsInserted() { occupiedDebounce.restart(); }
        function onRowsRemoved() { occupiedDebounce.restart(); }
        function onModelReset() { occupiedDebounce.restart(); }
    }

    Component.onCompleted: refreshOccupied()

    function switchToDesktop(oneBasedIndex) {
        var msg = new DBus.dbusMessage({
            service: "org.kde.KWin",
            path: "/KWin",
            iface: "org.kde.KWin",
            member: "setCurrentDesktop",
            arguments: [new DBus.int32(oneBasedIndex)]
        });
        DBus.SessionBus.asyncCall(msg);
    }

    fullRepresentation: Item {
        Layout.minimumWidth: wsRow.implicitWidth + 18
        Layout.preferredWidth: wsRow.implicitWidth + 18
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

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: function(wheel) {
                var ids = virtualDesktopInfo.desktopIds;
                if (!ids || ids.length < 2) return;
                var cur = ids.indexOf(root.activeDesktopId);
                if (cur < 0) cur = 0;
                var next = wheel.angleDelta.y > 0
                    ? (cur - 1 + ids.length) % ids.length
                    : (cur + 1) % ids.length;
                root.switchToDesktop(next + 1);
            }
        }

        RowLayout {
            id: wsRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: virtualDesktopInfo.desktopIds.length

                delegate: MouseArea {
                    id: wsItem
                    readonly property var desktopId: virtualDesktopInfo.desktopIds[index]
                    readonly property bool isActive: desktopId === root.activeDesktopId
                    readonly property bool isOccupied: Boolean(root.occupiedMap[String(desktopId)])
                    readonly property string labelText: {
                        var names = virtualDesktopInfo.desktopNames;
                        return (names && names[index]) ? names[index] : String(index + 1);
                    }

                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    implicitWidth: isActive ? 26 : 22
                    implicitHeight: 24

                    onClicked: root.switchToDesktop(index + 1)

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.implicitWidth
                        height: 22
                        radius: 7
                        color: wsItem.isActive
                            ? "#d9384e"
                            : (wsItem.containsMouse ? "#2a2a33" : "transparent")

                        Behavior on width { NumberAnimation { duration: 120 } }
                        Behavior on color { ColorAnimation { duration: 120 } }

                        PlasmaComponents.Label {
                            anchors.centerIn: parent
                            text: wsItem.labelText
                            font.family: "JetBrainsMono Nerd Font"
                            font.bold: true
                            font.pixelSize: 12
                            color: wsItem.isActive
                                ? "#fafafa"
                                : (wsItem.isOccupied ? "#e6e6eb" : "#5e5e6c")
                        }

                        // Punto sutil si hay ventanas abiertas en un escritorio inactivo
                        Rectangle {
                            visible: !wsItem.isActive && wsItem.isOccupied
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 1
                            width: 4
                            height: 2
                            radius: 1
                            color: "#e8586b"
                        }
                    }
                }
            }
        }
    }
}
