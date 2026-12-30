import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    toolTipMainText: "Atajos de teclado (Hyprland)"
    toolTipSubText: "Haz clic para ver la leyenda de atajos"

    // Envuelve el widget hermano systemtray con la misma píldora obsidiana (sin Panel Colorizer)
    function extractPluginId(obj) {
        if (!obj) return "";
        try {
            if (obj.applet && obj.applet.Plasmoid && obj.applet.Plasmoid.pluginName) return String(obj.applet.Plasmoid.pluginName);
            if (obj.Plasmoid && obj.Plasmoid.pluginName) return String(obj.Plasmoid.pluginName);
            if (obj.applet && obj.applet.pluginName) return String(obj.applet.pluginName);
        } catch (e) {}
        return "";
    }

    property var injectedTrayPill: null

    function styleSiblingSystemTray(startItem) {
        try {
            var p = startItem ? startItem.parent : null;
            for (var depth = 0; depth < 12 && p; depth++) {
                var kids = p.children;
                if (kids && kids.length >= 2) {
                    for (var i = 0; i < kids.length; i++) {
                        var c = kids[i];
                        if (!c) continue;
                        if (extractPluginId(c) === "org.kde.plasma.systemtray") {
                            for (var k = 0; k < c.children.length; k++) {
                                if (c.children[k] && c.children[k].objectName === "roninTrayPill") {
                                    root.injectedTrayPill = c.children[k];
                                    return true;
                                }
                            }
                            root.injectedTrayPill = Qt.createQmlObject(
                                'import QtQuick; Rectangle { objectName: "roninTrayPill"; anchors.fill: parent; anchors.topMargin: 3; anchors.bottomMargin: 3; anchors.leftMargin: -7; anchors.rightMargin: -7; z: -1; radius: 10; color: "#e616161b"; border.width: 1; border.color: "#bf34343f" }',
                                c
                            );
                            return true;
                        }
                    }
                }
                p = p.parent;
            }
        } catch (e) {}
        return false;
    }

    Component.onDestruction: {
        if (injectedTrayPill) {
            try { injectedTrayPill.destroy(); } catch (e) {}
            injectedTrayPill = null;
        }
    }

    compactRepresentation: MouseArea {
        id: compactRoot
        hoverEnabled: true
        Layout.minimumWidth: Kirigami.Units.iconSizes.smallMedium + 18
        Layout.preferredWidth: Layout.minimumWidth
        Layout.fillHeight: true

        onClicked: root.expanded = !root.expanded

        Timer {
            id: trayStyleTimer
            property int attempts: 0
            interval: 350
            running: true
            repeat: true
            onTriggered: {
                attempts++;
                if (root.styleSiblingSystemTray(compactRoot) || attempts >= 10) {
                    stop();
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 10
            color: compactRoot.containsMouse || root.expanded
                ? "#f024181c"
                : "#e616161b"
            border.width: 1
            border.color: compactRoot.containsMouse || root.expanded
                ? "#d9384e"
                : "#bf34343f"
        }

        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.smallMedium
            height: Kirigami.Units.iconSizes.smallMedium
            source: "input-keyboard-symbolic"
            active: compactRoot.containsMouse || root.expanded
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 600
        Layout.preferredHeight: 660
        Layout.minimumWidth: 540
        Layout.minimumHeight: 460

        readonly property var sections: [
            {
                title: "Aplicaciones y lanzador",
                items: [
                    { keys: "Meta + Espacio / R", desc: "Buscador KRunner (apps, archivos, apagar)" },
                    { keys: "Meta + Enter", desc: "Abrir terminal (Kitty + Fish)" },
                    { keys: "Meta + B", desc: "Abrir navegador (Brave)" },
                    { keys: "Meta + E", desc: "Gestor de archivos (Dolphin)" }
                ]
            },
            {
                title: "Ventanas (estilo Hyprland)",
                items: [
                    { keys: "Meta + Q / C", desc: "Cerrar ventana activa" },
                    { keys: "Meta + V", desc: "Flotar / acoplar ventana activa" },
                    { keys: "Meta + Alt + Flechas", desc: "Acoplar ventana (o Meta+Flechas sin tiling)" },
                    { keys: "Meta + F", desc: "Maximizar / restaurar ventana" },
                    { keys: "Meta + Shift + F", desc: "Pantalla completa (Fullscreen)" },
                    { keys: "Meta + M", desc: "Minimizar ventana activa (Alt+Tab recupera)" },
                    { keys: "Meta + Clic izq / der", desc: "Mover / redimensionar ventana" }
                ]
            },
            {
                title: "Tiling automático (Krohnkite)",
                items: [
                    { keys: "Meta + T", desc: "Activar / desactivar tiling" },
                    { keys: "Meta + Shift + T", desc: "Volver al layout Tile" },
                    { keys: "Meta + Flechas / HJKL", desc: "Mover foco entre ventanas" },
                    { keys: "Meta + Shift + Flechas / HJKL", desc: "Mover o intercambiar ventana" },
                    { keys: "Meta + Ctrl + Flechas / HJKL", desc: "Redimensionar ventana en mosaico" },
                    { keys: "Meta + Shift + Enter", desc: "Poner ventana como principal" },
                    { keys: "Meta + I / D", desc: "Más / menos ventanas en columna izquierda" },
                    { keys: "Meta + \\", desc: "Cambiar layout (Tile, Espiral…)" }
                ]
            },
            {
                title: "Escritorios, monitores y sistema",
                items: [
                    { keys: "Meta + 1..4", desc: "Cambiar al escritorio 1..4" },
                    { keys: "Meta + Shift / Ctrl + 1..4", desc: "Enviar ventana al escritorio 1..4" },
                    { keys: "Meta + O", desc: "Cambiar foco al siguiente monitor" },
                    { keys: "Meta + Shift + O", desc: "Enviar ventana al siguiente monitor" },
                    { keys: "Meta + Shift + Alt + Flechas", desc: "Enviar ventana al monitor izq/der/arr/abj" },
                    { keys: "Meta + W", desc: "Vista general (Overview)" },
                    { keys: "Ctrl + Alt + L", desc: "Bloquear pantalla" },
                    { keys: "Ctrl + Alt + Supr", desc: "Apagar / reiniciar / cerrar sesión" }
                ]
            }
        ]

        PlasmaComponents.ScrollView {
            id: scrollView
            anchors.fill: parent
            anchors.margins: 12
            clip: true
            contentWidth: availableWidth
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

            ColumnLayout {
                width: scrollView.availableWidth - 4
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Kirigami.Icon {
                        source: "input-keyboard-symbolic"
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                    }

                    PlasmaComponents.Label {
                        text: "Atajos estilo Hyprland · Ronin Noir"
                        font.bold: true
                        font.pixelSize: 15
                        color: "#e6e6eb"
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(217/255, 56/255, 78/255, 0.35)
                }

                Repeater {
                    model: sections

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        PlasmaComponents.Label {
                            text: modelData.title
                            font.bold: true
                            font.pixelSize: 12
                            color: "#e8586b"
                            Layout.topMargin: 4
                        }

                        Repeater {
                            model: modelData.items

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: rowContent.implicitHeight + 10
                                radius: 7
                                color: Qt.rgba(36/255, 36/255, 42/255, 0.65)
                                border.width: 1
                                border.color: Qt.rgba(72/255, 72/255, 84/255, 0.45)

                                RowLayout {
                                    id: rowContent
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    anchors.topMargin: 5
                                    anchors.bottomMargin: 5
                                    spacing: 12

                                    Item {
                                        Layout.preferredWidth: Math.max(215, keyBadge.width)
                                        Layout.minimumWidth: Math.max(215, keyBadge.width)
                                        implicitHeight: keyBadge.height

                                        Rectangle {
                                            id: keyBadge
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: keyLabel.implicitWidth + 14
                                            height: keyLabel.implicitHeight + 6
                                            radius: 5
                                            color: "#141418"
                                            border.width: 1
                                            border.color: Qt.rgba(217/255, 56/255, 78/255, 0.55)

                                            PlasmaComponents.Label {
                                                id: keyLabel
                                                anchors.centerIn: parent
                                                text: modelData.keys
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.bold: true
                                                font.pixelSize: 11
                                                color: "#e8586b"
                                            }
                                        }
                                    }

                                    PlasmaComponents.Label {
                                        text: modelData.desc
                                        font.pixelSize: 12
                                        color: "#e6e6eb"
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
