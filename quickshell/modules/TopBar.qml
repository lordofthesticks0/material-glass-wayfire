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
    WlrLayershell.namespace: "material-glass-bar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    readonly property string glassSurfaceNamespace: "material-glass-bar"

    LiquidGlassBackdrop {
        id: barBackdrop
        targetScreen: bar.targetScreen
        useScreencopy: false
        surfaceNamespace: "material-glass-bar"
        suspended: GlassBridge.connected
        cropHeight: 128
    }

    // Material Glass top bar surface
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

        // LEFT CLUSTER: System Menu + GNOME Workspace Pill + Weather Pill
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

                SpringDriver {
                    id: sysSpring
                    hovered: sysMouse.containsMouse
                    pressed: sysMouse.pressed
                    hoverScaleX: 1.06; hoverScaleY: 1.07
                    pressScaleX: 0.93; pressScaleY: 0.92
                }
                transform: Scale {
                    xScale: sysSpring.scaleX; yScale: sysSpring.scaleY
                    origin.x: sysBtn.width * 0.5; origin.y: sysBtn.height * 0.5
                }

                FedoraLogo {
                    anchors.centerIn: parent
                    size: 17
                }

                MouseArea {
                    id: sysMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const pt = sysBtn.mapToItem(barSurface, sysBtn.width * 0.5, sysBtn.height * 0.5);
                        barSurface.triggerGlow(pt.x, pt.y, 0.85);
                        ShellState.togglePopover("system");
                    }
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
                clip: true

                Behavior on implicitWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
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
                                : (hasWindows ? Theme.indicatorStrong : Theme.indicatorMuted)

                            Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const pt = parent.mapToItem(barSurface, parent.width * 0.5, parent.height * 0.5);
                                    barSurface.triggerGlow(pt.x, pt.y, 0.7);
                                    WayfireService.switchWorkspace(modelData.x, modelData.y);
                                }
                            }
                        }
                    }
                }
            }

            // Weather Pill (logo + temperature; expands to WeatherPopover on click)
            Rectangle {
                id: weatherPill
                implicitWidth: weatherRow.implicitWidth + 16
                implicitHeight: 24
                radius: Theme.radiusPill
                color: ShellState.activePopover === "weather"
                    ? Theme.accentSoft
                    : (weatherMouse.containsMouse ? Theme.glassTileHover : Theme.glassTile)
                border.width: 1
                border.color: ShellState.activePopover === "weather" ? Theme.accentBorder : Theme.glassBorder
                clip: true

                Behavior on implicitWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                SpringDriver {
                    id: weatherSpring
                    hovered: weatherMouse.containsMouse
                    pressed: weatherMouse.pressed
                    hoverScaleX: 1.05; hoverScaleY: 1.06
                    pressScaleX: 0.94; pressScaleY: 0.93
                }
                transform: Scale {
                    xScale: weatherSpring.scaleX; yScale: weatherSpring.scaleY
                    origin.x: weatherPill.width * 0.5; origin.y: weatherPill.height * 0.5
                }

                Row {
                    id: weatherRow
                    anchors.centerIn: parent
                    spacing: 5

                    MaterialIcon {
                        icon: SystemService.weatherIcon
                        size: 15
                        color: ShellState.activePopover === "weather" ? Theme.accent : Theme.textPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: SystemService.weatherTemp
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: weatherMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            SystemService.refreshWeather();
                        } else {
                            const pt = weatherPill.mapToItem(barSurface, weatherPill.width * 0.5, weatherPill.height * 0.5);
                            barSurface.triggerGlow(pt.x, pt.y, 0.85);
                            const pos = weatherPill.mapToItem(null, 0, 0);
                            ShellState.openWeatherPopover(pos.x);
                        }
                    }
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

            SpringDriver {
                id: clockSpring
                hovered: clockMouse.containsMouse
                pressed: clockMouse.pressed
                hoverScaleX: 1.05; hoverScaleY: 1.06
                pressScaleX: 0.94; pressScaleY: 0.93
            }
            transform: Scale {
                xScale: clockSpring.scaleX; yScale: clockSpring.scaleY
                origin.x: clockPill.width * 0.5; origin.y: clockPill.height * 0.5
            }

            Row {
                id: clockRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    visible: ShellConfig.clockShowDate
                    text: Qt.formatDateTime(SystemService.now, ShellConfig.clockDateFormat)
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    color: Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                }

                TextMetrics {
                    id: clockTimeMetrics
                    font: clockTimeText.font
                    text: clockTimeText.text.replace(/[0-9]/g, "8")
                }

                Text {
                    id: clockTimeText
                    text: Qt.formatDateTime(SystemService.now, ShellConfig.effectiveTimeFormat)
                    font.family: ShellConfig.clockFontFamily !== "" ? ShellConfig.clockFontFamily : Theme.fontSans
                    font.pixelSize: ShellConfig.clockFontSize
                    font.weight: Font.DemiBold
                    font.letterSpacing: ShellConfig.clockLetterSpacing
                    font.features: ({ "tnum": 1 })
                    width: Math.ceil(Math.max(implicitWidth, clockTimeMetrics.advanceWidth))
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.textPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: clockMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const pt = clockPill.mapToItem(barSurface, clockPill.width * 0.5, clockPill.height * 0.5);
                    barSurface.triggerGlow(pt.x, pt.y, 0.85);
                    ShellState.togglePopover("calendar");
                }
            }
        }

        // RIGHT CLUSTER: Tray + Control Center Pill
        RowLayout {
            id: rightCluster
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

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

                SpringDriver {
                    id: statusSpring
                    hovered: statusMouse.containsMouse
                    pressed: statusMouse.pressed
                    hoverScaleX: 1.04; hoverScaleY: 1.06
                    pressScaleX: 0.95; pressScaleY: 0.93
                }
                transform: Scale {
                    xScale: statusSpring.scaleX; yScale: statusSpring.scaleY
                    origin.x: statusPill.width * 0.5; origin.y: statusPill.height * 0.5
                }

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
                    onClicked: {
                        const pt = statusPill.mapToItem(barSurface, statusPill.width * 0.5, statusPill.height * 0.5);
                        barSurface.triggerGlow(pt.x, pt.y, 0.85);
                        ShellState.togglePopover("control");
                    }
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
