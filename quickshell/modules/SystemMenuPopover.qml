import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../components"

Item {
    id: sysMenuWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "system"

    GlassCard {
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 10
        anchors.left: parent.left
        anchors.leftMargin: 12
        width: 274
        implicitHeight: menuCol.implicitHeight + 24
        radius: Theme.radiusLg
        elevated: true
        borderAlpha: 0.24
        backdrop: sysMenuWin.backdrop
        opacity: sysMenuWin.revealed ? 1.0 : 0.0
        scale: sysMenuWin.revealed ? 1.0 : 0.96
        transformOrigin: Item.TopLeft

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: menuCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 6

            // ABOUT THIS MACHINE CARD
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 68
                radius: Theme.radiusMd
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 10

                    Rectangle {
                        width: 40; height: 40; radius: 12
                        color: Theme.accentSoft
                        border.width: 1; border.color: Theme.accentBorder
                        Image {
                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            source: "file:///usr/share/pixmaps/fedora-logo-sprite.svg"
                            sourceSize: Qt.size(56, 56)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: "Fedora 44 · Wayfire"
                            font.family: Theme.fontSans; font.pixelSize: 13; font.weight: Font.Bold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: SystemService.userName + "@" + SystemService.hostName + " · up " + SystemService.uptimeText
                            font.family: Theme.fontMono; font.pixelSize: 10
                            color: Theme.textSecondary
                            elide: Text.ElideRight; width: parent.width
                        }
                        Text {
                            text: "RAM " + SystemService.ramDetail
                            font.family: Theme.fontSans; font.pixelSize: 10
                            color: Theme.textMuted
                        }
                    }
                }
            }

            // MENU ACTIONS
            Repeater {
                model: [
                    { label: "Mission Control", hint: "Super+A", ic: "view_cozy", act: "expo" },
                    { label: "Window Spread", hint: "Super+S", ic: "grid_view", act: "scale" },
                    { label: "Toggle Widgets", hint: "Super+W", ic: "widgets", act: "widgets" },
                    { label: "Wayfire Config Manager", hint: "WCM", ic: "tune", act: "wcm" },
                    { label: "System Settings", hint: "GNOME", ic: "settings", act: "settings" },
                    { label: "Reload Shell", hint: "QS", ic: "refresh", act: "reload" }
                ]

                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    height: 32
                    radius: Theme.radiusXs
                    color: itemM.containsMouse ? Theme.accentSoft : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        MaterialIcon {
                            icon: modelData.ic
                            size: 16
                            color: itemM.containsMouse ? Theme.accent : Theme.textSecondary
                        }
                        Text {
                            text: modelData.label
                            font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium
                            color: Theme.textPrimary
                            Layout.fillWidth: true
                        }
                        Text {
                            text: modelData.hint
                            font.family: Theme.fontMono; font.pixelSize: 10
                            color: Theme.textMuted
                        }
                    }

                    MouseArea {
                        id: itemM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            ShellState.closePopovers();
                            if (modelData.act === "expo") WayfireService.toggleExpo();
                            else if (modelData.act === "scale") WayfireService.toggleScale();
                            else if (modelData.act === "widgets") ShellState.widgetsVisible = !ShellState.widgetsVisible;
                            else if (modelData.act === "wcm") Quickshell.execDetached(["wcm"]);
                            else if (modelData.act === "settings") Quickshell.execDetached(["gnome-control-center"]);
                            else if (modelData.act === "reload") Quickshell.reload(false);
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
                Layout.topMargin: 2
                Layout.bottomMargin: 2
            }

            // POWER ACTIONS ROW
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { label: "Lock", ic: "lock", cmd: ["hyprlock"], danger: false },
                        { label: "Sleep", ic: "bedtime", cmd: ["systemctl", "suspend"], danger: false },
                        { label: "Reboot", ic: "restart_alt", cmd: ["systemctl", "reboot"], danger: false },
                        { label: "Log Out", ic: "logout", cmd: ["wayland-logout"], danger: true }
                    ]

                    Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        height: 46
                        radius: Theme.radiusSm
                        color: pwrM.containsMouse
                            ? (modelData.danger ? Qt.rgba(1.0, 0.39, 0.44, 0.28) : Theme.glassTileHover)
                            : Theme.glassTile
                        border.width: 1
                        border.color: pwrM.containsMouse && modelData.danger ? Theme.red : Theme.glassBorder

                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            MaterialIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                icon: modelData.ic
                                size: 17
                                color: modelData.danger ? Theme.red : Theme.textPrimary
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                font.family: Theme.fontSans; font.pixelSize: 10
                                color: Theme.textSecondary
                            }
                        }

                        MouseArea {
                            id: pwrM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ShellState.closePopovers();
                                Quickshell.execDetached(modelData.cmd);
                            }
                        }
                    }
                }
            }
        }
    }
}
