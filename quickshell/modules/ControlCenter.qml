import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../services"
import "../components"

Item {
    id: ccWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "control" || card.opacity > 0.004

    property bool logoutRevealed: false
    property real dwellProgress: 0.0
    property bool soundOutputsExpanded: false

    function resetLogoutReveal() {
        logoutRevealTimer.stop();
        dwellAnim.stop();
        dwellProgress = 0.0;
        logoutRevealed = false;
    }

    onVisibleChanged: {
        if (!visible) {
            resetLogoutReveal();
            soundOutputsExpanded = false;
        }
    }

    Keys.onEscapePressed: ShellState.closePopovers()

    Timer {
        id: logoutRevealTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (accountMouse.containsMouse && ccWin.visible) {
                ccWin.logoutRevealed = true;
            }
        }
    }

    NumberAnimation {
        id: dwellAnim
        target: ccWin
        property: "dwellProgress"
        from: 0.0
        to: 1.0
        duration: logoutRevealTimer.interval
    }

    GlassCard {
        id: card
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 10
        anchors.right: parent.right
        anchors.rightMargin: 12
        width: 348
        implicitHeight: contentCol.implicitHeight + 32
        radius: Theme.radiusLg
        elevated: true
        borderAlpha: 0.24
        backdrop: ccWin.backdrop
        bouncyReveal: true
        revealed: ccWin.revealed
        revealEdge: Item.TopRight

        // Absorb clicks inside popover
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 10

            // ACCOUNT INFO CARD (GDM profile picture; hover dwell reveals Log Out)
            Rectangle {
                id: accountCard
                Layout.fillWidth: true
                implicitHeight: 58
                radius: Theme.radiusMd
                color: ccWin.logoutRevealed
                    ? (accountMouse.pressed ? Theme.dangerHover : Theme.dangerSoft)
                    : Theme.glassTile
                border.width: 1
                border.color: ccWin.logoutRevealed ? Theme.red : Theme.glassBorder

                Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // Default account profile view
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 11
                    opacity: ccWin.logoutRevealed ? 0.0 : 1.0
                    scale: ccWin.logoutRevealed ? 0.96 : 1.0

                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    ClippingRectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        radius: 20
                        color: Theme.accentSoft
                        border.width: 1
                        border.color: Theme.accentBorder

                        Image {
                            id: avatarImg
                            anchors.fill: parent
                            source: SystemService.avatarPath !== "" ? ("file://" + SystemService.avatarPath) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            mipmap: true
                            sourceSize: Qt.size(96, 96)
                            visible: status === Image.Ready
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            visible: avatarImg.status !== Image.Ready
                            icon: "person"
                            size: 20
                            color: Theme.accent
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        Text {
                            text: SystemService.realName !== "" ? SystemService.realName : SystemService.userName
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                            elide: Text.ElideRight
                            width: parent.width
                        }

                        Text {
                            text: SystemService.userName + "@" + SystemService.hostName
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.textSecondary
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    MaterialIcon {
                        icon: "logout"
                        size: 16
                        color: accountMouse.containsMouse ? Theme.textSecondary : Theme.textMuted
                        opacity: accountMouse.containsMouse ? 0.85 : 0.45
                        Layout.rightMargin: 4
                        Behavior on opacity { NumberAnimation { duration: 140 } }
                    }
                }

                // Hover-dwell revealed Log Out action
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 11
                    opacity: ccWin.logoutRevealed ? 1.0 : 0.0
                    scale: ccWin.logoutRevealed ? 1.0 : 0.96

                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    Rectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        radius: 20
                        color: Theme.dangerSoft
                        border.width: 1
                        border.color: Theme.dangerBorder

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
                        spacing: 1

                        Text {
                            text: "Log Out"
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: Theme.red
                        }

                        Text {
                            text: "Click to end session"
                            font.family: Theme.fontSans
                            font.pixelSize: 10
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
                    width: Math.max(0, (accountCard.width - Theme.radiusMd * 2) * ccWin.dwellProgress)
                    color: Theme.dangerBorder
                    opacity: accountMouse.containsMouse && !ccWin.logoutRevealed && ccWin.dwellProgress > 0.02 ? 1.0 : 0.0

                    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: accountMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: ccWin.logoutRevealed ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onContainsMouseChanged: {
                        if (containsMouse) {
                            ccWin.dwellProgress = 0.0;
                            dwellAnim.restart();
                            logoutRevealTimer.restart();
                        } else {
                            ccWin.resetLogoutReveal();
                        }
                    }
                    onClicked: {
                        if (ccWin.logoutRevealed) {
                            ShellState.closePopovers();
                            Quickshell.execDetached(["wayland-logout"]);
                        }
                    }
                }
            }

            // TOP UTILITY BAR (GNOME Quick Settings header)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    visible: SystemService.hasBattery
                    implicitWidth: batRow.implicitWidth + 16
                    implicitHeight: 30
                    radius: Theme.radiusPill
                    color: Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder

                    Row {
                        id: batRow
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialIcon {
                            icon: SystemService.batteryIcon()
                            size: 16
                            color: SystemService.batteryCharging ? Theme.green : Theme.textPrimary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: SystemService.batteryPercent + "%" + (SystemService.batteryCharging ? " · Charging" : (SystemService.batteryWatts > 0.5 ? (" · " + SystemService.batteryWatts.toFixed(1) + "W") : ""))
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: Theme.textPrimary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Repeater {
                    model: [
                        { ic: "screenshot_region", act: "shot" },
                        { ic: "settings", act: "settings" }
                    ]

                    Rectangle {
                        required property var modelData
                        width: 30
                        height: 30
                        radius: 15
                        color: hdrM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                        border.width: 1
                        border.color: Theme.glassBorder

                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: modelData.ic
                            size: 16
                            color: Theme.textPrimary
                        }

                        MouseArea {
                            id: hdrM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ShellState.closePopovers();
                                if (modelData.act === "shot") Quickshell.execDetached([ShellState.homeDir + "/.local/bin/wf-screenshot", "area"]);
                                else if (modelData.act === "settings") Quickshell.execDetached(["gnome-control-center"]);
                            }
                        }
                    }
                }
            }

            // 2x2 CONNECTIVITY & MODE PILLS (macOS + GNOME Quick Settings)
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                // Wi-Fi Tile
                Rectangle {
                    id: wifiTile
                    Layout.fillWidth: true
                    height: 54
                    radius: Theme.radiusMd
                    color: (SystemService.wifiEnabled || SystemService.ethernetConnected) ? Theme.accentSoft : Theme.glassTile
                    border.width: 1
                    border.color: (SystemService.wifiEnabled || SystemService.ethernetConnected) ? Theme.accentBorder : Theme.glassBorder

                    SpringDriver {
                        id: wifiSpring
                        hovered: wifiMouse.containsMouse
                        pressed: wifiMouse.pressed
                        hoverScaleX: 1.03; hoverScaleY: 1.04
                        pressScaleX: 0.96; pressScaleY: 0.95
                    }
                    transform: Scale {
                        xScale: wifiSpring.scaleX; yScale: wifiSpring.scaleY
                        origin.x: wifiTile.width * 0.5; origin.y: wifiTile.height * 0.5
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10

                        Rectangle {
                            width: 32; height: 32; radius: 16
                            color: (SystemService.wifiEnabled || SystemService.ethernetConnected) ? Theme.accent : Theme.glassTileHover
                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: SystemService.wifiIcon()
                                size: 17
                                color: (SystemService.wifiEnabled || SystemService.ethernetConnected) ? Theme.accentFg : Theme.textPrimary
                            }
                        }
                        Column {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: SystemService.ethernetConnected ? "Ethernet" : "Wi-Fi"
                                font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }
                            Text {
                                text: SystemService.ethernetConnected ? "Connected" : (SystemService.wifiEnabled ? (SystemService.wifiSsid || "On") : "Off")
                                font.family: Theme.fontSans; font.pixelSize: 10
                                color: Theme.textSecondary
                                elide: Text.ElideRight; width: parent.width
                            }
                        }
                    }

                    MouseArea {
                        id: wifiMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SystemService.toggleWifi()
                    }
                }

                // Bluetooth Tile
                Rectangle {
                    Layout.fillWidth: true
                    height: 54
                    radius: Theme.radiusMd
                    color: SystemService.btEnabled ? Theme.accentSoft : Theme.glassTile
                    border.width: 1
                    border.color: SystemService.btEnabled ? Theme.accentBorder : Theme.glassBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10

                        Rectangle {
                            width: 32; height: 32; radius: 16
                            color: SystemService.btEnabled ? Theme.accent : Theme.glassTileHover
                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: SystemService.btEnabled ? "bluetooth" : "bluetooth_disabled"
                                size: 17
                                color: SystemService.btEnabled ? Theme.accentFg : Theme.textPrimary
                            }
                        }
                        Column {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Bluetooth"
                                font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }
                            Text {
                                text: SystemService.btEnabled ? (SystemService.btConnectedName || "On") : "Off"
                                font.family: Theme.fontSans; font.pixelSize: 10
                                color: Theme.textSecondary
                                elide: Text.ElideRight; width: parent.width
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SystemService.toggleBluetooth()
                    }
                }

                // Do Not Disturb Tile
                Rectangle {
                    Layout.fillWidth: true
                    height: 54
                    radius: Theme.radiusMd
                    color: ShellState.dnd ? Qt.rgba(Theme.purple.r, Theme.purple.g, Theme.purple.b, Theme.isLight ? 0.20 : 0.25) : Theme.glassTile
                    border.width: 1
                    border.color: ShellState.dnd ? Theme.purple : Theme.glassBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10

                        Rectangle {
                            width: 32; height: 32; radius: 16
                            color: ShellState.dnd ? Theme.purple : Theme.glassTileHover
                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: ShellState.dnd ? "do_not_disturb_on" : "notifications"
                                size: 17
                                color: ShellState.dnd ? Theme.m3OnTertiary : Theme.textPrimary
                            }
                        }
                        Column {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Focus"
                                font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }
                            Text {
                                text: ShellState.dnd ? "Do Not Disturb" : "Alerts On"
                                font.family: Theme.fontSans; font.pixelSize: 10
                                color: Theme.textSecondary
                                elide: Text.ElideRight; width: parent.width
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.dnd = !ShellState.dnd
                    }
                }

                // Power Profile Tile (GNOME style)
                Rectangle {
                    Layout.fillWidth: true
                    height: 54
                    radius: Theme.radiusMd
                    color: SystemService.powerProfileName === "Performance" ? Qt.rgba(Theme.orange.r, Theme.orange.g, Theme.orange.b, Theme.isLight ? 0.18 : 0.22) : Theme.glassTile
                    border.width: 1
                    border.color: SystemService.powerProfileName === "Performance" ? Theme.orange : Theme.glassBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10

                        Rectangle {
                            width: 32; height: 32; radius: 16
                            color: SystemService.powerProfileName === "Performance"
                                ? Theme.orange
                                : (SystemService.powerProfileName === "Power Saver" ? Theme.green : Theme.glassTileHover)
                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: SystemService.powerProfileName === "Performance" ? "bolt" : (SystemService.powerProfileName === "Power Saver" ? "eco" : "speed")
                                size: 17
                                color: SystemService.powerProfileName === "Balanced" ? Theme.textPrimary : Theme.statusFg
                            }
                        }
                        Column {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Power"
                                font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold
                                color: Theme.textPrimary
                            }
                            Text {
                                text: SystemService.powerProfileName
                                font.family: Theme.fontSans; font.pixelSize: 10
                                color: Theme.textSecondary
                                elide: Text.ElideRight; width: parent.width
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SystemService.cyclePowerProfile()
                    }
                }
            }

            // WAYFIRE & SHELL QUICK CHIPS
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    height: 32
                    radius: Theme.radiusPill
                    color: Theme.isLight ? Theme.accentSoft : Theme.glassTile
                    border.width: 1
                    border.color: Theme.isLight ? Theme.accentBorder : Theme.glassBorder

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialIcon { icon: Theme.isLight ? "light_mode" : "dark_mode"; size: 15; color: Theme.isLight ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: Theme.isLight ? "Light" : "Dark"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Theme.toggleMode()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 32
                    radius: Theme.radiusPill
                    color: ShellState.widgetsVisible ? Theme.accentSoft : Theme.glassTile
                    border.width: 1
                    border.color: ShellState.widgetsVisible ? Theme.accentBorder : Theme.glassBorder

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialIcon { icon: "widgets"; size: 15; color: ShellState.widgetsVisible ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: "Widgets"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.widgetsVisible = !ShellState.widgetsVisible
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 32
                    radius: Theme.radiusPill
                    color: ShellState.wobblyEnabled ? Theme.accentSoft : Theme.glassTile
                    border.width: 1
                    border.color: ShellState.wobblyEnabled ? Theme.accentBorder : Theme.glassBorder

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialIcon { icon: "water"; size: 15; color: ShellState.wobblyEnabled ? Theme.accent : Theme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: "Wobbly"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.toggleWobbly()
                    }
                }
            }

            // SLIDERS SECTION (Sound + Brightness)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: slidersCol.implicitHeight + 22
                radius: Theme.radiusMd
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                ColumnLayout {
                    id: slidersCol
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Sound"
                                font.family: Theme.fontSans; font.pixelSize: 11; font.weight: Font.DemiBold
                                color: Theme.textSecondary
                            }

                            Item { Layout.fillWidth: true }

                            // Expandable output device selector pill
                            Rectangle {
                                id: outputTogglePill
                                visible: SystemService.audioSinks.length > 0
                                Layout.maximumWidth: 214
                                implicitWidth: Math.min(214, outPillRow.implicitWidth + 14)
                                implicitHeight: 22
                                radius: Theme.radiusPill
                                color: ccWin.soundOutputsExpanded
                                    ? Theme.accentSoft
                                    : (outPillM.containsMouse ? Theme.glassTileHover : Theme.inputBg)
                                border.width: 1
                                border.color: ccWin.soundOutputsExpanded ? Theme.accentBorder : Theme.glassBorder

                                Behavior on color { ColorAnimation { duration: 140 } }
                                Behavior on border.color { ColorAnimation { duration: 140 } }

                                RowLayout {
                                    id: outPillRow
                                    anchors.fill: parent
                                    anchors.leftMargin: 7
                                    anchors.rightMargin: 5
                                    spacing: 4

                                    MaterialIcon {
                                        icon: SystemService.audioSinkIcon(SystemService.sink)
                                        size: 13
                                        color: ccWin.soundOutputsExpanded ? Theme.accent : Theme.textSecondary
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: SystemService.activeSinkLabel
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                    }

                                    MaterialIcon {
                                        icon: "expand_more"
                                        size: 14
                                        color: ccWin.soundOutputsExpanded ? Theme.accent : Theme.textMuted
                                        rotation: ccWin.soundOutputsExpanded ? 180 : 0
                                        Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                    }
                                }

                                MouseArea {
                                    id: outPillM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ccWin.soundOutputsExpanded = !ccWin.soundOutputsExpanded
                                }
                            }
                        }

                        PillSlider {
                            Layout.fillWidth: true
                            value: SystemService.volume
                            maxValue: 1.0
                            icon: SystemService.volumeIcon()
                            muted: SystemService.muted
                            fillColor: Theme.accent
                            onMoved: v => SystemService.setVolume(v)
                            onIconClicked: SystemService.toggleMute()
                        }

                        // Collapsible sound output device list
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: ccWin.soundOutputsExpanded
                                ? Math.min(156, sinkListCol.implicitHeight + 6)
                                : 0
                            visible: implicitHeight > 0.5
                            clip: true

                            Behavior on implicitHeight {
                                NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                            }

                            Flickable {
                                anchors.fill: parent
                                anchors.topMargin: 4
                                contentWidth: width
                                contentHeight: sinkListCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                interactive: contentHeight > height

                                ColumnLayout {
                                    id: sinkListCol
                                    width: parent.width
                                    spacing: 4

                                    Repeater {
                                        model: SystemService.audioSinks

                                        Rectangle {
                                            required property var modelData
                                            readonly property bool isActive: SystemService.sink !== null && modelData && SystemService.sink.id === modelData.id

                                            Layout.fillWidth: true
                                            implicitHeight: 34
                                            radius: Theme.radiusSm
                                            color: isActive
                                                ? Theme.accentSoft
                                                : (sinkRowM.containsMouse ? Theme.glassTileHover : "transparent")
                                            border.width: 1
                                            border.color: isActive ? Theme.accentBorder : (sinkRowM.containsMouse ? Theme.glassBorder : "transparent")

                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 9
                                                anchors.rightMargin: 9
                                                spacing: 8

                                                MaterialIcon {
                                                    icon: SystemService.audioSinkIcon(modelData)
                                                    size: 16
                                                    color: isActive ? Theme.accent : Theme.textSecondary
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: SystemService.audioSinkLabel(modelData)
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 12
                                                    font.weight: isActive ? Font.DemiBold : Font.Normal
                                                    color: Theme.textPrimary
                                                    elide: Text.ElideRight
                                                }

                                                MaterialIcon {
                                                    visible: isActive
                                                    icon: "check"
                                                    size: 16
                                                    color: Theme.accent
                                                }
                                            }

                                            MouseArea {
                                                id: sinkRowM
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: SystemService.setDefaultAudioSink(modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Display"
                                font.family: Theme.fontSans; font.pixelSize: 11; font.weight: Font.DemiBold
                                color: Theme.textSecondary
                            }

                            Item { Layout.fillWidth: true }

                            // Display Mode popup trigger pill (matches Sound output pill above)
                            Rectangle {
                                id: displayModePill
                                Layout.maximumWidth: 214
                                implicitWidth: Math.min(214, dispPillRow.implicitWidth + 14)
                                implicitHeight: 22
                                radius: Theme.radiusPill
                                color: DisplayService.hasExternal
                                    ? (dispPillM.containsMouse ? Theme.accentStrong : Theme.accentSoft)
                                    : (dispPillM.containsMouse ? Theme.glassTileHover : Theme.inputBg)
                                border.width: 1
                                border.color: DisplayService.hasExternal ? Theme.accentBorder : Theme.glassBorder

                                Behavior on color { ColorAnimation { duration: 140 } }
                                Behavior on border.color { ColorAnimation { duration: 140 } }

                                RowLayout {
                                    id: dispPillRow
                                    anchors.fill: parent
                                    anchors.leftMargin: 7
                                    anchors.rightMargin: 5
                                    spacing: 4

                                    MaterialIcon {
                                        icon: DisplayService.modeIcon
                                        size: 13
                                        color: DisplayService.hasExternal ? Theme.accent : Theme.textSecondary
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: DisplayService.shortModeLabel
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                    }

                                    MaterialIcon {
                                        icon: "chevron_right"
                                        size: 14
                                        color: DisplayService.hasExternal ? Theme.accent : Theme.textMuted
                                    }
                                }

                                MouseArea {
                                    id: dispPillM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.activePopover = "displays"
                                }
                            }
                        }

                        PillSlider {
                            visible: SystemService.hasBacklight
                            Layout.fillWidth: true
                            value: SystemService.brightness
                            minValue: 0.05
                            maxValue: 1.0
                            icon: SystemService.brightness > 0.6 ? "brightness_high" : (SystemService.brightness > 0.3 ? "brightness_medium" : "brightness_low")
                            fillColor: Theme.amber
                            onMoved: v => SystemService.setBrightness(v)
                        }
                    }
                }
            }

            // NOW PLAYING MINI CARD (when media player present)
            Rectangle {
                visible: SystemService.hasActiveMedia
                Layout.fillWidth: true
                height: 66
                radius: Theme.radiusMd
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 10

                    ClippingRectangle {
                        width: 46; height: 46; radius: 10
                        color: Theme.glassTileHover
                        MediaArtImage {
                            anchors.fill: parent
                            artUrl: SystemService.mediaArtUrl
                            fallbackIcon: "music_note"
                            iconSize: 22
                            iconColor: Theme.accent
                            pixelSize: 46
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: SystemService.mediaTitle
                            font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold
                            color: Theme.textPrimary; elide: Text.ElideRight; width: parent.width
                        }
                        Text {
                            text: SystemService.mediaArtist
                            font.family: Theme.fontSans; font.pixelSize: 11
                            color: Theme.textSecondary; elide: Text.ElideRight; width: parent.width
                        }
                    }

                    Row {
                        spacing: 4
                        Repeater {
                            model: [
                                { ic: "skip_previous", act: "prev" },
                                { ic: SystemService.mediaPlaying ? "pause" : "play_arrow", act: "toggle" },
                                { ic: "skip_next", act: "next" }
                            ]
                            Rectangle {
                                required property var modelData
                                width: 28; height: 28; radius: 14
                                color: mpM.containsMouse ? Theme.glassTileHover : "transparent"
                                MaterialIcon { anchors.centerIn: parent; icon: modelData.ic; size: 18; color: Theme.textPrimary }
                                MouseArea {
                                    id: mpM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const p = SystemService.activePlayer;
                                        if (!p) return;
                                        if (modelData.act === "prev") p.previous();
                                        else if (modelData.act === "next") p.next();
                                        else p.togglePlaying();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
                Layout.topMargin: 2
            }

            // POWER ACTIONS ROW
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        { label: "Lock", ic: "lock", cmd: [], powerAction: "lock", danger: false },
                        { label: "Sleep", ic: "bedtime", cmd: ["systemctl", "suspend"], powerAction: "", danger: false },
                        { label: "Reboot", ic: "restart_alt", cmd: [], powerAction: "reboot", danger: false },
                        { label: "Shutdown", ic: "power_settings_new", cmd: [], powerAction: "shutdown", danger: true }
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
                                font.family: Theme.fontSans
                                font.pixelSize: 10
                                color: Theme.textSecondary
                            }
                        }

                        MouseArea {
                            id: pwrM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.powerAction === "lock") {
                                    LockState.lock(false);
                                } else if (modelData.powerAction !== "") {
                                    ShellState.requestPowerAction(modelData.powerAction);
                                } else {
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
}
