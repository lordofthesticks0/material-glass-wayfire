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

    // Extra vertical headroom lets fallback drop shadows render unclipped while
    // exclusiveZone stays Theme.barHeight and mask restricts input strictly to the pills.
    implicitHeight: Theme.barHeight + 36
    exclusiveZone: Theme.barHeight
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "material-glass-bar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    readonly property string glassSurfaceNamespace: "material-glass-bar"

    mask: Region {
        Region { item: leftPill }
        Region { item: dynamicIsland }
        Region { item: rightPill }
    }

    LiquidGlassBackdrop {
        id: barBackdrop
        targetScreen: bar.targetScreen
        useScreencopy: false
        surfaceNamespace: "material-glass-bar"
        suspended: GlassBridge.connected
    }

    // LEFT PILL: Unified Liquid Glass pill hosting System Menu, Workspaces & Weather
    GlassCard {
        id: leftPill
        anchors.left: parent.left
        anchors.leftMargin: 12
        y: IslandService.compactTopY
        implicitWidth: Math.round(leftCluster.implicitWidth + 4)
        height: IslandService.compactHeight
        radius: height * 0.5
        backdrop: barBackdrop
        color: Theme.barBg
        borderAlpha: 0.22

        Behavior on implicitWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

        RowLayout {
            id: leftCluster
            anchors.centerIn: parent
            spacing: 3

            // System Menu Button (macOS Apple / GNOME menu hybrid)
            Rectangle {
                id: sysBtn
                implicitWidth: 30
                implicitHeight: 22
                radius: height * 0.5
                color: ShellState.activePopover === "system"
                    ? Theme.accentSoft
                    : (sysMouse.containsMouse ? Theme.glassTileHover : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                SpringDriver {
                    id: sysSpring
                    hovered: sysMouse.containsMouse
                    pressed: sysMouse.pressed
                    hoverScaleX: 1.06; hoverScaleY: 1.06
                    pressScaleX: 0.93; pressScaleY: 0.93
                }
                transform: Scale {
                    xScale: sysSpring.scaleX; yScale: sysSpring.scaleY
                    origin.x: sysBtn.width * 0.5; origin.y: sysBtn.height * 0.5
                }

                FedoraLogo {
                    anchors.centerIn: parent
                    size: 16
                }

                MouseArea {
                    id: sysMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const pt = sysBtn.mapToItem(leftPill, sysBtn.width * 0.5, sysBtn.height * 0.5);
                        leftPill.triggerGlow(pt.x, pt.y, 0.55);
                        ShellState.togglePopover("system");
                    }
                }
            }

            Rectangle {
                implicitWidth: 1
                implicitHeight: 12
                radius: 0.5
                color: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, Theme.isLight ? 0.14 : 0.16)
            }

            // Overview / Workspaces Segment
            Rectangle {
                id: wsPill
                implicitWidth: wsRow.implicitWidth + 14
                implicitHeight: 22
                radius: height * 0.5
                color: wsMouse.containsMouse ? Theme.glassTileHover : "transparent"
                clip: true

                Behavior on implicitWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.RightButton
                    onClicked: WayfireService.toggleOverview()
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
                                    const pt = parent.mapToItem(leftPill, parent.width * 0.5, parent.height * 0.5);
                                    leftPill.triggerGlow(pt.x, pt.y, 0.5);
                                    WayfireService.switchWorkspace(modelData.x, modelData.y);
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                implicitWidth: 1
                implicitHeight: 12
                radius: 0.5
                color: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, Theme.isLight ? 0.14 : 0.16)
            }

            // Weather Segment (icon + temperature; expands to WeatherPopover on click)
            Rectangle {
                id: weatherPill
                implicitWidth: weatherRow.implicitWidth + 14
                implicitHeight: 22
                radius: height * 0.5
                color: ShellState.activePopover === "weather"
                    ? Theme.accentSoft
                    : (weatherMouse.containsMouse ? Theme.glassTileHover : "transparent")
                clip: true

                Behavior on implicitWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                SpringDriver {
                    id: weatherSpring
                    hovered: weatherMouse.containsMouse
                    pressed: weatherMouse.pressed
                    hoverScaleX: 1.05; hoverScaleY: 1.05
                    pressScaleX: 0.94; pressScaleY: 0.94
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
                            const pt = weatherPill.mapToItem(leftPill, weatherPill.width * 0.5, weatherPill.height * 0.5);
                            leftPill.triggerGlow(pt.x, pt.y, 0.55);
                            const pos = weatherPill.mapToItem(null, 0, 0);
                            ShellState.openWeatherPopover(pos.x);
                        }
                    }
                }
            }
        }
    }

    // CENTER CLUSTER: Apple-style Dynamic Island (Clock + Media + Antigravity Agents)
    DynamicIslandBar {
        id: dynamicIsland
        anchors.horizontalCenter: parent.horizontalCenter
        y: IslandService.compactTopY
    }

    // RIGHT PILL: Unified Liquid Glass pill hosting System Tray & Control Center Status
    GlassCard {
        id: rightPill
        anchors.right: parent.right
        anchors.rightMargin: 12
        y: IslandService.compactTopY
        implicitWidth: Math.round(rightCluster.implicitWidth + 4)
        height: IslandService.compactHeight
        radius: height * 0.5
        backdrop: barBackdrop
        color: Theme.barBg
        borderAlpha: 0.22

        Behavior on implicitWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

        RowLayout {
            id: rightCluster
            anchors.centerIn: parent
            spacing: 3

            // System Tray Icons
            Row {
                id: trayRow
                Layout.leftMargin: 2
                spacing: 2
                visible: SystemTray.items && SystemTray.items.values.length > 0

                Repeater {
                    model: SystemTray.items

                    Rectangle {
                        id: trayBtn
                        required property SystemTrayItem modelData
                        width: 24
                        height: 22
                        radius: height * 0.5
                        color: trayMouse.containsMouse ? Theme.glassTileHover : "transparent"

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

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
                                const pt = trayBtn.mapToItem(rightPill, trayBtn.width * 0.5, trayBtn.height * 0.5);
                                rightPill.triggerGlow(pt.x, pt.y, 0.5);
                                const pos = trayBtn.mapToItem(null, 0, 0);
                                if (mouse.button === Qt.LeftButton) {
                                    if (modelData.onlyMenu) modelData.display(bar, Math.round(pos.x), Theme.barHeight);
                                    else modelData.activate();
                                } else if (mouse.button === Qt.RightButton) {
                                    modelData.display(bar, Math.round(pos.x), Theme.barHeight);
                                } else if (mouse.button === Qt.MiddleButton) {
                                    modelData.secondaryActivate();
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: trayRow.visible
                implicitWidth: 1
                implicitHeight: 12
                radius: 0.5
                color: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, Theme.isLight ? 0.14 : 0.16)
            }

            // Unified GNOME / macOS Control Center Status Segment
            Rectangle {
                id: statusPill
                implicitWidth: statusRow.implicitWidth + 16
                implicitHeight: 22
                radius: height * 0.5
                color: ShellState.activePopover === "control"
                    ? Theme.accentSoft
                    : (statusMouse.containsMouse ? Theme.glassTileHover : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                SpringDriver {
                    id: statusSpring
                    hovered: statusMouse.containsMouse
                    pressed: statusMouse.pressed
                    hoverScaleX: 1.04; hoverScaleY: 1.05
                    pressScaleX: 0.95; pressScaleY: 0.94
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
                        const pt = statusPill.mapToItem(rightPill, statusPill.width * 0.5, statusPill.height * 0.5);
                        rightPill.triggerGlow(pt.x, pt.y, 0.55);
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
