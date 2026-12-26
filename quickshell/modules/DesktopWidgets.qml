import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../services"
import "../components"

PanelWindow {
    id: widgetLayer

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // Keep always mapped so toggling widgets never triggers Qt 6.11.3 Wayland remap crashes
    visible: true

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "material-glass-widget"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Show the Now Playing widget whenever an active media track is loaded (playing or paused);
    // hide when nothing is playing (no player or empty "Nothing Playing" state), with a brief
    // 350ms hide grace so metadata blanks during track changes don't flicker.
    readonly property bool hasMedia: SystemService.hasActiveMedia && SystemService.mediaTitle !== "Nothing Playing"
    property bool mediaShown: hasMedia

    function syncMediaVisibility() {
        if (hasMedia) {
            mediaHideDelay.stop();
            mediaShown = true;
        } else {
            mediaHideDelay.restart();
        }
    }

    onHasMediaChanged: syncMediaVisibility()

    Timer {
        id: mediaHideDelay
        interval: 350
        repeat: false
        onTriggered: {
            if (!widgetLayer.hasMedia) {
                widgetLayer.mediaShown = false;
            }
        }
    }

    LiquidGlassBackdrop {
        id: widgetBackdrop
        targetScreen: widgetLayer.targetScreen
        useScreencopy: false
    }

    Item {
        id: zeroMask
        width: 0
        height: 0
    }

    // Only intercept clicks over the left & right widget columns when visible
    mask: Region {
        Region { item: ShellState.widgetsVisible ? leftCol : zeroMask }
        Region { item: ShellState.widgetsVisible ? rightCol : zeroMask }
    }

    // LEFT WIDGET STACK: Centered Hero Day & Date + Notifications & Settings Icon Buttons
    Column {
        id: leftCol
        visible: ShellState.widgetsVisible
        anchors.left: parent.left
        anchors.leftMargin: 20
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 16
        width: 296
        spacing: 14

        // 1. HERO DAY & DATE WIDGET (click opens Calendar popover)
        GlassCard {
            id: dateHeroCard
            readonly property date currentDayDate: new Date(SystemService.nowMinuteMs)

            width: parent.width
            height: 112
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: ShellState.activePopover === "calendar"
                    ? Theme.accentSoft
                    : (dateHeroMouse.containsMouse ? Theme.glassTileHover : "transparent")
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 4

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.formatDateTime(dateHeroCard.currentDayDate, "dddd")
                    font.family: Theme.fontSans
                    font.pixelSize: 34
                    font.weight: Font.Bold
                    font.variableAxes: ({ "opsz": 32 })
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 24
                    color: Theme.textPrimary
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.formatDateTime(dateHeroCard.currentDayDate, "MMMM d, yyyy")
                    font.family: Theme.fontSans
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
            }

            MouseArea {
                id: dateHeroMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ShellState.togglePopover("calendar")
            }
        }

        // 2. LARGE ICON ACTIONS: Notifications Center (Bell) + Settings (Gear)
        Row {
            width: parent.width
            spacing: 14

            // Notifications Center Bell Button
            GlassCard {
                width: (parent.width - 14) / 2
                height: 74
                widgetSurface: true
                radius: Theme.radiusLg
                backdrop: widgetBackdrop

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: ShellState.activePopover === "notifications"
                        ? Theme.accentSoft
                        : (notifBtnMouse.containsMouse ? Theme.glassTileHover : "transparent")
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }

                Item {
                    anchors.centerIn: parent
                    width: 34
                    height: 34

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: ShellState.dnd
                            ? "notifications_off"
                            : (NotifService.unreadCount > 0 ? "notifications_active" : "notifications")
                        size: 30
                        filled: ShellState.activePopover === "notifications" || NotifService.unreadCount > 0
                        color: ShellState.activePopover === "notifications"
                            ? Theme.accent
                            : (ShellState.dnd ? Theme.purple : Theme.textPrimary)
                    }

                    Rectangle {
                        visible: ShellState.dnd || NotifService.unreadCount > 0
                        anchors.top: parent.top
                        anchors.right: parent.right
                        width: 8
                        height: 8
                        radius: 4
                        color: ShellState.dnd ? Theme.purple : Theme.accent
                    }
                }

                MouseArea {
                    id: notifBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.togglePopover("notifications")
                }
            }

            // Settings Gear Button
            GlassCard {
                width: (parent.width - 14) / 2
                height: 74
                widgetSurface: true
                radius: Theme.radiusLg
                backdrop: widgetBackdrop

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: ShellState.activePopover === "settings"
                        ? Theme.accentSoft
                        : (settingsBtnMouse.containsMouse ? Theme.glassTileHover : "transparent")
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "settings"
                    size: 30
                    filled: ShellState.activePopover === "settings"
                    color: ShellState.activePopover === "settings" ? Theme.accent : Theme.textPrimary
                }

                MouseArea {
                    id: settingsBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.togglePopover("settings")
                }
            }
        }
    }

    // RIGHT WIDGET STACK: Compact Telemetry & Quota Rings + Now Playing Media
    Column {
        id: rightCol
        visible: ShellState.widgetsVisible
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 16
        width: 306
        spacing: 14

        // 2. COMPACT TELEMETRY & WEEKLY ANTIGRAVITY QUOTA RINGS
        GlassCard {
            width: parent.width
            height: 86
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop

            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14

                CircularGauge {
                    Layout.fillWidth: true
                    value: SystemService.cpuUsage
                    showLabel: false
                    icon: "memory"
                    ringColor: Theme.accent
                }

                CircularGauge {
                    Layout.fillWidth: true
                    value: SystemService.ramUsage
                    showLabel: false
                    icon: "developer_board"
                    ringColor: Theme.purple
                }

                CircularGauge {
                    Layout.fillWidth: true
                    value: SystemService.agyQuotaLoaded ? SystemService.geminiWeeklyFraction : 0.0
                    valueText: SystemService.agyQuotaLoaded ? (SystemService.geminiWeeklyPercent + "%") : "--"
                    markerValue: SystemService.agyQuotaLoaded ? SystemService.geminiWeeklyPace : -1.0
                    innerValue: SystemService.agyQuotaLoaded ? SystemService.gemini5hFraction : -1.0
                    innerRingColor: !SystemService.agyQuotaLoaded
                        ? Theme.textMuted
                        : (SystemService.gemini5hFraction <= 0.20
                            ? Theme.red
                            : (SystemService.gemini5hFraction <= 0.50 ? Theme.amber : Theme.accent))
                    showLabel: false
                    icon: "auto_awesome"
                    ringColor: !SystemService.agyQuotaLoaded
                        ? Theme.textMuted
                        : (SystemService.geminiWeeklyFraction <= 0.20
                            ? Theme.red
                            : (SystemService.geminiWeeklyFraction <= 0.50 ? Theme.amber : Theme.cyan))

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SystemService.refreshAgyQuota()
                    }
                }

                CircularGauge {
                    Layout.fillWidth: true
                    value: SystemService.cpuTemp > 0 ? Math.min(1.0, SystemService.cpuTemp / 100.0) : 0.0
                    valueText: SystemService.cpuTemp > 0 ? (SystemService.cpuTemp + "°C") : "--"
                    showLabel: false
                    icon: "thermostat"
                    ringColor: SystemService.cpuTemp <= 0
                        ? Theme.textMuted
                        : (SystemService.cpuTemp >= 80
                            ? Theme.red
                            : (SystemService.cpuTemp >= 65 ? Theme.amber : Theme.green))
                }
            }
        }

        // 3. NOW PLAYING MEDIA & AUDIO VISUALIZER WIDGET (auto-hides when nothing is playing)
        GlassCard {
            id: mediaCard
            width: parent.width
            height: 132
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetY: mediaSlide.y
            transformOrigin: Item.Top
            visible: opacity > 0.001
            enabled: widgetLayer.mediaShown

            transform: Translate { id: mediaSlide }

            state: widgetLayer.mediaShown ? "shown" : "hidden"
            states: [
                State {
                    name: "hidden"
                    PropertyChanges {
                        mediaCard.opacity: 0.0
                        mediaCard.scale: 0.95
                        mediaSlide.y: -14
                    }
                },
                State {
                    name: "shown"
                    PropertyChanges {
                        mediaCard.opacity: 1.0
                        mediaCard.scale: 1.0
                        mediaSlide.y: 0
                    }
                }
            ]
            transitions: [
                Transition {
                    from: "hidden"; to: "shown"
                    ParallelAnimation {
                        NumberAnimation { target: mediaCard; property: "opacity"; duration: 750; easing.type: Easing.OutCubic }
                        NumberAnimation { target: mediaCard; property: "scale"; duration: 800; easing.type: Easing.OutQuint }
                        NumberAnimation { target: mediaSlide; property: "y"; duration: 800; easing.type: Easing.OutQuint }
                    }
                },
                Transition {
                    from: "shown"; to: "hidden"
                    ParallelAnimation {
                        NumberAnimation { target: mediaCard; property: "opacity"; duration: 420; easing.type: Easing.InOutCubic }
                        NumberAnimation { target: mediaCard; property: "scale"; duration: 420; easing.type: Easing.InOutCubic }
                        NumberAnimation { target: mediaSlide; property: "y"; duration: 420; easing.type: Easing.InOutCubic }
                    }
                }
            ]

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                // Album Art or Stylish Vinyl Placeholder
                ClippingRectangle {
                    Layout.preferredWidth: 84
                    Layout.preferredHeight: 84
                    Layout.alignment: Qt.AlignVCenter
                    radius: 14
                    color: Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder

                    Image {
                        anchors.fill: parent
                        source: SystemService.mediaArtUrl
                        fillMode: Image.PreserveAspectCrop
                        visible: SystemService.mediaArtUrl !== ""
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: SystemService.mediaArtUrl === ""
                        icon: "album"
                        size: 36
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    // Top row: Track Info on left + Tall real-time CAVA visualizer on right
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 4

                            MarqueeText {
                                text: SystemService.mediaTitle
                                maxChars: 12
                                fontFamily: Theme.fontSans
                                fontPixelSize: 14
                                fontWeight: Font.Bold
                                color: Theme.textPrimary
                                active: ShellState.widgetsVisible && mediaCard.visible
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.preferredWidth: 0
                            }

                            MarqueeText {
                                text: SystemService.mediaArtist !== "" ? SystemService.mediaArtist : "Play music to control here"
                                maxChars: 15
                                fontFamily: Theme.fontSans
                                fontPixelSize: 12
                                fontWeight: Font.Normal
                                color: Theme.textSecondary
                                active: ShellState.widgetsVisible && mediaCard.visible
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.preferredWidth: 0
                            }
                        }

                        // Real-time CAVA spectrum visualizer
                        Item {
                            id: widgetEqRow
                            readonly property int barCount: SystemService.audioSpectrumBars
                            readonly property int barWidth: 4
                            readonly property int barGap: 3
                            Layout.preferredWidth: barCount * barWidth + (barCount - 1) * barGap
                            Layout.minimumWidth: Layout.preferredWidth
                            Layout.maximumWidth: Layout.preferredWidth
                            Layout.preferredHeight: 58
                            Layout.minimumHeight: 58
                            Layout.maximumHeight: 58
                            Layout.alignment: Qt.AlignVCenter

                            Repeater {
                                model: widgetEqRow.barCount

                                Rectangle {
                                    required property int index
                                    readonly property real level: (SystemService.audioSpectrum && index < SystemService.audioSpectrum.length)
                                        ? SystemService.audioSpectrum[index]
                                        : 0.0
                                    readonly property real barHeight: 4.0 + (widgetEqRow.height - 4.0) * level

                                    x: index * (widgetEqRow.barWidth + widgetEqRow.barGap)
                                    width: widgetEqRow.barWidth
                                    height: barHeight
                                    y: widgetEqRow.height - height
                                    radius: 2
                                    color: (SystemService.audioSpectrumActive || SystemService.mediaPlaying)
                                        ? Theme.accent
                                        : Theme.glassBorderStrong

                                    Behavior on height { NumberAnimation { duration: 55; easing.type: Easing.OutQuad } }
                                    Behavior on color { ColorAnimation { duration: 300 } }
                                }
                            }
                        }
                    }

                    // Full-width Playback Controls (beside album art)
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        spacing: 8

                        Repeater {
                            model: [
                                { ic: "skip_previous", act: "prev" },
                                { ic: SystemService.mediaPlaying ? "pause" : "play_arrow", act: "toggle" },
                                { ic: "skip_next", act: "next" }
                            ]

                            Rectangle {
                                required property var modelData
                                readonly property bool isMain: modelData.act === "toggle"
                                Layout.fillWidth: true
                                Layout.preferredWidth: isMain ? 74 : 46
                                Layout.preferredHeight: 30
                                radius: Theme.radiusPill
                                color: isMain
                                    ? (ctrlM.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent)
                                    : (ctrlM.containsMouse ? Theme.glassTileHover : Theme.glassTile)
                                border.width: isMain ? 0 : 1
                                border.color: ctrlM.containsMouse ? Theme.glassBorderStrong : Theme.glassBorder

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: modelData.ic
                                    size: isMain ? 20 : 18
                                    color: isMain ? Theme.accentFg : Theme.textPrimary
                                }

                                MouseArea {
                                    id: ctrlM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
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
        }
    }
}
