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

    LiquidGlassBackdrop {
        id: barBackdrop
        targetScreen: bar.targetScreen
        useScreencopy: false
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

        // LEFT CLUSTER: System Menu + GNOME Workspace Pill + Live Music Pill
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

                FedoraLogo {
                    anchors.centerIn: parent
                    size: 17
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

            // Live Now-Playing Pill (smooth crossfade, fluid equalizer, smart title + artist elision)
            Rectangle {
                id: mediaPill
                visible: SystemService.hasActiveMedia
                readonly property bool isAnimated: SystemService.mediaPlaying && ShellConfig.mediaAnimate
                readonly property bool hasArtist: SystemService.mediaArtist !== ""
                readonly property real maxTextBudget: 340
                readonly property real sepTotalWidth: hasArtist ? (Math.ceil(mediaSep.implicitWidth) + 12) : 0

                readonly property var textWidths: {
                    const tW = Math.ceil(mediaTitleMeasure.implicitWidth);
                    const aW = hasArtist ? Math.ceil(mediaArtistMeasure.implicitWidth) : 0;
                    if (!hasArtist) {
                        return { title: Math.min(tW, maxTextBudget), artist: 0 };
                    }
                    const budget = Math.max(80, maxTextBudget - sepTotalWidth);
                    if (tW + aW <= budget) {
                        return { title: tW, artist: aW };
                    }
                    // If either title or artist is too long, keep the shorter one intact and elide only the longer one
                    const minTitle = 110;
                    const minArtist = 90;
                    if (tW >= aW) {
                        if (aW <= budget - minTitle) {
                            return { title: budget - aW, artist: aW };
                        }
                    } else {
                        if (tW <= budget - minArtist) {
                            return { title: tW, artist: budget - tW };
                        }
                    }
                    // Fallback if both individually exceed budget
                    const tw = Math.round(budget * 0.56);
                    return { title: tw, artist: budget - tw };
                }

                property real playBlend: isAnimated ? 1.0 : 0.0
                Behavior on playBlend { NumberAnimation { duration: 650; easing.type: Easing.InOutCubic } }

                implicitWidth: mediaRow.implicitWidth + 20
                implicitHeight: 24
                radius: Theme.radiusPill
                color: mediaMouse.containsMouse
                    ? Theme.glassTileHover
                    : Qt.rgba(
                        Theme.glassTile.r + (Theme.accent.r - Theme.glassTile.r) * (0.45 * playBlend),
                        Theme.glassTile.g + (Theme.accent.g - Theme.glassTile.g) * (0.45 * playBlend),
                        Theme.glassTile.b + (Theme.accent.b - Theme.glassTile.b) * (0.45 * playBlend),
                        Theme.glassTile.a + 0.06 * playBlend
                    )
                border.width: 1
                border.color: Qt.rgba(
                    Theme.glassBorder.r + (Theme.accent.r - Theme.glassBorder.r) * playBlend,
                    Theme.glassBorder.g + (Theme.accent.g - Theme.glassBorder.g) * playBlend,
                    Theme.glassBorder.b + (Theme.accent.b - Theme.glassBorder.b) * playBlend,
                    Theme.glassBorder.a + playBlend * (0.28 + 0.22 * eqState.glow)
                )
                clip: true

                Behavior on color { ColorAnimation { duration: 240 } }
                Behavior on implicitWidth { NumberAnimation { duration: Theme.animSlow; easing.type: Easing.InOutCubic } }

                QtObject {
                    id: eqState
                    property real phase: 0.0
                    readonly property real glow: 0.5 + 0.5 * Math.sin(phase * 0.65)
                }

                FrameAnimation {
                    running: mediaPill.visible && mediaPill.playBlend > 0.005
                    onTriggered: {
                        const dt = Math.min(frameTime, 0.05);
                        eqState.phase = (eqState.phase + dt * 3.0) % (Math.PI * 2000);
                    }
                }

                // Hidden width measurers for smart single-side elision
                Text {
                    id: mediaTitleMeasure
                    visible: false
                    text: SystemService.mediaTitle
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                Text {
                    id: mediaArtistMeasure
                    visible: false
                    text: SystemService.mediaArtist
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.Normal
                }

                Row {
                    id: mediaRow
                    anchors.centerIn: parent
                    spacing: 6

                    // Smooth crossfade between calm music note (paused) and fluid 4-bar equalizer (playing)
                    Item {
                        width: 14
                        height: 14
                        anchors.verticalCenter: parent.verticalCenter

                        MaterialIcon {
                            anchors.centerIn: parent
                            opacity: 1.0 - mediaPill.playBlend
                            visible: opacity > 0.01
                            icon: (!ShellConfig.mediaAnimate && SystemService.mediaPlaying) ? "graphic_eq" : "music_note"
                            size: 14
                            color: SystemService.mediaPlaying ? Theme.accent : Theme.textSecondary
                        }

                        Item {
                            id: barEqContainer
                            anchors.centerIn: parent
                            width: 14
                            height: 12
                            opacity: mediaPill.playBlend
                            visible: opacity > 0.01

                            Repeater {
                                model: 4

                                Rectangle {
                                    required property int index
                                    readonly property real w1: 0.5 + 0.5 * Math.sin(eqState.phase * (0.85 + index * 0.16) + index * 1.55)
                                    readonly property real w2: 0.5 + 0.5 * Math.sin(eqState.phase * (1.32 - index * 0.11) + index * 2.35 + 0.7)
                                    readonly property real wave: 0.62 * w1 + 0.38 * w2
                                    readonly property real activeH: 3.0 + 9.0 * (0.20 + 0.80 * wave)

                                    x: index * 4
                                    width: 2
                                    height: 3.0 + (activeH - 3.0) * mediaPill.playBlend
                                    y: barEqContainer.height - height
                                    radius: 1
                                    color: Theme.accent
                                }
                            }
                        }
                    }

                    Text {
                        text: SystemService.mediaTitle
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        width: mediaPill.textWidths.title
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        id: mediaSep
                        visible: mediaPill.hasArtist
                        text: "·"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Theme.textMuted
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        visible: mediaPill.hasArtist
                        text: SystemService.mediaArtist
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Normal
                        color: Theme.textSecondary
                        width: mediaPill.textWidths.artist
                        elide: Text.ElideRight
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
                    visible: ShellConfig.clockShowDate
                    text: Qt.formatDateTime(SystemService.now, ShellConfig.clockDateFormat)
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: Qt.formatDateTime(SystemService.now, ShellConfig.effectiveTimeFormat)
                    font.family: ShellConfig.clockFontFamily !== "" ? ShellConfig.clockFontFamily : Theme.fontSans
                    font.pixelSize: ShellConfig.clockFontSize
                    font.weight: Font.Bold
                    font.letterSpacing: ShellConfig.clockLetterSpacing
                    font.features: ({ "tnum": 1 })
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

        // RIGHT CLUSTER: Tray + Widgets Toggle + Spotlight + Control Center Pill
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
