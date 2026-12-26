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

    property bool logoutRevealed: false
    property real dwellProgress: 0.0

    function resetLogoutReveal() {
        logoutRevealTimer.stop();
        dwellAnim.stop();
        dwellProgress = 0.0;
        logoutRevealed = false;
    }

    onVisibleChanged: {
        if (!visible) resetLogoutReveal();
    }

    Timer {
        id: logoutRevealTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (aboutMouse.containsMouse && sysMenuWin.visible) {
                sysMenuWin.logoutRevealed = true;
            }
        }
    }

    NumberAnimation {
        id: dwellAnim
        target: sysMenuWin
        property: "dwellProgress"
        from: 0.0
        to: 1.0
        duration: logoutRevealTimer.interval
    }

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

            // ABOUT THIS MACHINE CARD (hover dwell reveals Log Out)
            Rectangle {
                id: aboutCard
                Layout.fillWidth: true
                implicitHeight: 62
                radius: Theme.radiusMd
                color: sysMenuWin.logoutRevealed
                    ? (aboutMouse.pressed ? Theme.dangerHover : Theme.dangerSoft)
                    : Theme.glassTile
                border.width: 1
                border.color: sysMenuWin.logoutRevealed ? Theme.red : Theme.glassBorder

                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // Default machine info view
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 10
                    opacity: sysMenuWin.logoutRevealed ? 0.0 : 1.0
                    scale: sysMenuWin.logoutRevealed ? 0.96 : 1.0

                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    Rectangle {
                        Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 12
                        color: Theme.accentSoft
                        border.width: 1; border.color: Theme.accentBorder
                        FedoraLogo {
                            anchors.centerIn: parent
                            size: 26
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        Text {
                            text: "Fedora 44"
                            font.family: Theme.fontSans; font.pixelSize: 13; font.weight: Font.Bold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: SystemService.userName + "@" + SystemService.hostName
                            font.family: Theme.fontMono; font.pixelSize: 10
                            color: Theme.textSecondary
                            elide: Text.ElideRight; width: parent.width
                        }
                    }
                }

                // Hover-dwell revealed Log Out action
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 10
                    opacity: sysMenuWin.logoutRevealed ? 1.0 : 0.0
                    scale: sysMenuWin.logoutRevealed ? 1.0 : 0.96

                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    Rectangle {
                        Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 12
                        color: Theme.dangerSoft
                        border.width: 1; border.color: Theme.dangerBorder
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "logout"
                            size: 20
                            color: Theme.red
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        Text {
                            text: "Log Out"
                            font.family: Theme.fontSans; font.pixelSize: 13; font.weight: Font.Bold
                            color: Theme.red
                        }
                        Text {
                            text: "Click to end session"
                            font.family: Theme.fontSans; font.pixelSize: 10
                            color: Theme.textSecondary
                        }
                    }
                }

                // Subtle bottom dwell progress hairline while arming Log Out
                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.radiusMd
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 1
                    height: 2
                    radius: 1
                    width: Math.max(0, (aboutCard.width - Theme.radiusMd * 2) * sysMenuWin.dwellProgress)
                    color: Theme.dangerBorder
                    opacity: aboutMouse.containsMouse && !sysMenuWin.logoutRevealed && sysMenuWin.dwellProgress > 0.02 ? 1.0 : 0.0

                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: aboutMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: sysMenuWin.logoutRevealed ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onContainsMouseChanged: {
                        if (containsMouse) {
                            sysMenuWin.dwellProgress = 0.0;
                            dwellAnim.restart();
                            logoutRevealTimer.restart();
                        } else {
                            sysMenuWin.resetLogoutReveal();
                        }
                    }
                    onClicked: {
                        if (sysMenuWin.logoutRevealed) {
                            ShellState.closePopovers();
                            Quickshell.execDetached(["wayland-logout"]);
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
                        { label: "Shutdown", ic: "power_settings_new", cmd: ["systemctl", "poweroff"], danger: true }
                    ]

                    Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        height: 46
                        radius: Theme.radiusSm
                        color: pwrM.containsMouse
                            ? (modelData.danger ? Theme.dangerHover : Theme.glassTileHover)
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
