import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import "../services"
import "../components"

PanelWindow {
    id: bar

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: Theme.barHeight
    exclusiveZone: Theme.barHeight
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "wayfire-shell-bar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    LiquidGlassBackdrop {
        id: barBackdrop
        targetScreen: bar.targetScreen
        useScreencopy: false
        blurStrength: 0.32
        blurMax: 14
    }

    // Liquid Glass macOS + GNOME top bar surface
    GlassCard {
        id: barSurface
        anchors.fill: parent
        backdrop: barBackdrop
        barMode: true
        radius: 0
        color: Theme.barBg
        borderAlpha: 0.16
        showSpecular: false

        // Bottom subtle glass divider
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.glassBorder
        }

        // LEFT CLUSTER: System Menu + GNOME Workspace Pill + Active App Title
        RowLayout {
            id: leftCluster
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // System Menu Button (macOS Apple / GNOME menu hybrid)
            Rectangle {
                id: sysBtn
                implicitWidth: 32
                implicitHeight: 24
                radius: Theme.radiusPill
                color: ShellState.activePopover === "system"
                    ? Theme.accentSoft
                    : (sysMouse.containsMouse ? Theme.glassTileHover : "transparent")
                border.width: ShellState.activePopover === "system" ? 1 : 0
                border.color: Theme.accentBorder

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                Image {
                    anchors.centerIn: parent
                    width: 17
                    height: 17
                    source: "file:///usr/share/pixmaps/fedora-logo-sprite.svg"
                    sourceSize: Qt.size(36, 36)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                }

                MouseArea {
                    id: sysMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.togglePopover("system")
                }
            }

            // GNOME Activities / Workspaces Pill
            Rectangle {
                id: wsPill
                implicitWidth: wsRow.implicitWidth + 16
                implicitHeight: 24
                radius: Theme.radiusPill
                color: wsMouse.containsMouse ? Theme.glassTileHover : Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.RightButton
                    onClicked: WayfireService.toggleExpo()
                    onWheel: wheel => {
                        if (wheel.angleDelta.y > 0) WayfireService.stepWorkspace(-1);
                        else if (wheel.angleDelta.y < 0) WayfireService.stepWorkspace(1);
                    }
                }

                Row {
                    id: wsRow
                    anchors.centerIn: parent
                    spacing: 6

                    Repeater {
                        model: WayfireService.workspaces

                        Rectangle {
                            required property var modelData
                            readonly property bool isActive: !!modelData.active
                            readonly property bool hasWindows: (modelData.count || 0) > 0

                            width: isActive ? 22 : (hasWindows ? 9 : 7)
                            height: 7
                            radius: Theme.radiusPill
                            anchors.verticalCenter: parent.verticalCenter
                            color: isActive
                                ? Theme.accent
                                : (hasWindows ? Qt.rgba(1, 1, 1, 0.58) : Qt.rgba(1, 1, 1, 0.24))

                            Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WayfireService.switchWorkspace(modelData.x, modelData.y)
                            }
                        }
                    }
                }
            }

            // Active App Name (macOS bold menu-bar style) + subtle window title
            Row {
                spacing: 8
                Layout.maximumWidth: 320

                Text {
                    text: {
                        const tl = ToplevelManager.activeToplevel;
                        if (tl && tl.appId) return WayfireService.prettyAppName(tl.appId, tl.title);
                        return WayfireService.focusedAppName;
                    }
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }

                Text {
                    readonly property string activeTitle: {
                        const tl = ToplevelManager.activeToplevel;
                        if (tl && tl.title) return tl.title;
                        return WayfireService.focusedTitle;
                    }
                    visible: activeTitle !== "" && activeTitle !== WayfireService.focusedAppName
                    text: activeTitle
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: Theme.textMuted
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 200)
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // CENTER CLUSTER: GNOME Clock & Date Pill + Notification Dot
        Rectangle {
            id: clockPill
            anchors.centerIn: parent
            implicitWidth: clockRow.implicitWidth + 20
            implicitHeight: 24
            radius: Theme.radiusPill
            color: ShellState.activePopover === "calendar"
                ? Theme.accentSoft
                : (clockMouse.containsMouse ? Theme.glassTileHover : "transparent")
            border.width: ShellState.activePopover === "calendar" ? 1 : 0
            border.color: Theme.accentBorder

            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            Row {
                id: clockRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: Qt.formatDateTime(SystemService.now, "ddd MMM d")
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: Qt.formatDateTime(SystemService.now, "HH:mm")
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }

                // DND Moon or Unread Badge
                MaterialIcon {
                    visible: ShellState.dnd
                    icon: "do_not_disturb_on"
                    size: 13
                    color: Theme.purple
                    anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                    visible: !ShellState.dnd && NotifService.unreadCount > 0
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.accent
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: clockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ShellState.togglePopover("calendar")
            }
        }

        // RIGHT CLUSTER: Media Pill + Tray + Widgets Toggle + Spotlight + Control Center Pill
        RowLayout {
            id: rightCluster
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Live Now-Playing Compact Pill
            Rectangle {
                visible: SystemService.hasActiveMedia
                implicitWidth: Math.min(mediaRow.implicitWidth + 16, 190)
                implicitHeight: 24
                radius: Theme.radiusPill
                color: mediaMouse.containsMouse ? Theme.glassTileHover : Theme.glassTile
                border.width: 1
                border.color: SystemService.mediaPlaying ? Theme.accentBorder : Theme.glassBorder
                clip: true

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                Row {
                    id: mediaRow
                    anchors.centerIn: parent
                    spacing: 6

                    MaterialIcon {
                        icon: SystemService.mediaPlaying ? "graphic_eq" : "music_note"
                        size: 14
                        color: SystemService.mediaPlaying ? Theme.accent : Theme.textSecondary
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: SystemService.mediaTitle
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, 140)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: mediaMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (!SystemService.activePlayer) return;
                        if (mouse.button === Qt.RightButton) SystemService.activePlayer.next();
                        else SystemService.activePlayer.togglePlaying();
                    }
                }
            }

            // System Tray Icons
            Row {
                spacing: 4
                visible: SystemTray.items && SystemTray.items.values.length > 0

                Repeater {
                    model: SystemTray.items

                    Rectangle {
                        id: trayBtn
                        required property SystemTrayItem modelData
                        width: 24
                        height: 24
                        radius: Theme.radiusPill
                        color: trayMouse.containsMouse ? Theme.glassTileHover : "transparent"

                        IconImage {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            source: modelData.icon || ""
                            visible: modelData.icon !== ""
                        }

                        MouseArea {
                            id: trayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.LeftButton) {
                                    if (modelData.onlyMenu) modelData.display(bar, trayBtn.x, bar.height);
                                    else modelData.activate();
                                } else if (mouse.button === Qt.RightButton) {
                                    modelData.display(bar, trayBtn.x, bar.height);
                                } else if (mouse.button === Qt.MiddleButton) {
                                    modelData.secondaryActivate();
                                }
                            }
                        }
                    }
                }
            }

            // Widgets Layer Toggle
            Rectangle {
                implicitWidth: 26
                implicitHeight: 24
                radius: Theme.radiusPill
                color: ShellState.widgetsVisible
                    ? Theme.accentSoft
                    : (widMouse.containsMouse ? Theme.glassTileHover : "transparent")
                border.width: ShellState.widgetsVisible ? 1 : 0
                border.color: Theme.accentBorder

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "widgets"
                    size: 15
                    color: ShellState.widgetsVisible ? Theme.accent : Theme.textSecondary
                }

                MouseArea {
                    id: widMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.widgetsVisible = !ShellState.widgetsVisible
                }
            }

            // Spotlight Trigger
            Rectangle {
                implicitWidth: 26
                implicitHeight: 24
                radius: Theme.radiusPill
                color: ShellState.activePopover === "spotlight"
                    ? Theme.accentSoft
                    : (spotMouse.containsMouse ? Theme.glassTileHover : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "search"
                    size: 16
                    color: ShellState.activePopover === "spotlight" ? Theme.accent : Theme.textPrimary
                }

                MouseArea {
                    id: spotMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.togglePopover("spotlight")
                }
            }

            // Unified GNOME / macOS Control Center Status Pill
            Rectangle {
                id: statusPill
                implicitWidth: statusRow.implicitWidth + 18
                implicitHeight: 24
                radius: Theme.radiusPill
                color: ShellState.activePopover === "control"
                    ? Theme.accentSoft
                    : (statusMouse.containsMouse ? Theme.glassTileHover : Theme.glassTile)
                border.width: 1
                border.color: ShellState.activePopover === "control" ? Theme.accentBorder : Theme.glassBorder

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 8

                    MaterialIcon {
                        icon: SystemService.wifiIcon()
                        size: 15
                        color: SystemService.wifiEnabled || SystemService.ethernetConnected ? Theme.textPrimary : Theme.textMuted
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    MaterialIcon {
                        icon: SystemService.btEnabled ? "bluetooth" : "bluetooth_disabled"
                        size: 15
                        color: SystemService.btConnectedName !== "" ? Theme.accent : (SystemService.btEnabled ? Theme.textPrimary : Theme.textMuted)
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    MaterialIcon {
                        icon: SystemService.volumeIcon()
                        size: 15
                        color: SystemService.muted ? Theme.textMuted : Theme.textPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Row {
                        visible: SystemService.hasBattery
                        spacing: 3
                        anchors.verticalCenter: parent.verticalCenter

                        MaterialIcon {
                            icon: SystemService.batteryIcon()
                            size: 15
                            color: SystemService.batteryCharging
                                ? Theme.green
                                : (SystemService.batteryPercent <= 18 ? Theme.red : Theme.textPrimary)
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: SystemService.batteryPercent + "%"
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                MouseArea {
                    id: statusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.togglePopover("control")
                    onWheel: wheel => {
                        const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                        SystemService.setVolume(SystemService.volume + delta);
                        ShellState.showOsd(SystemService.volumeIcon(), "Volume", SystemService.volume, SystemService.muted);
                    }
                }
            }
        }
    }
}
