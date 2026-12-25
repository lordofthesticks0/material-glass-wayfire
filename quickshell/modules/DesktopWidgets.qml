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

    margins {
        top: Theme.barHeight + 16
        bottom: 24
        left: 20
        right: 20
    }

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // Keep always mapped so toggling widgets never triggers Qt 6.11.3 Wayland remap crashes
    visible: true

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "material-glass-widget"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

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

    // LEFT WIDGET STACK: Hero Clock + Weather + Antigravity Quota
    Column {
        id: leftCol
        visible: ShellState.widgetsVisible
        anchors.left: parent.left
        anchors.top: parent.top
        width: 296
        spacing: 14

        // 1. HERO CLOCK & GREETING WIDGET
        GlassCard {
            width: parent.width
            height: 142
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            Column {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 4

                RowLayout {
                    width: parent.width

                    Text {
                        text: SystemService.greeting() + ", " + SystemService.userName
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.accent
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        implicitWidth: upText.implicitWidth + 12
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        color: Theme.glassTile
                        border.width: 1
                        border.color: Theme.glassBorder

                        Text {
                            id: upText
                            anchors.centerIn: parent
                            text: "up " + SystemService.uptimeText
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            color: Theme.textSecondary
                        }
                    }
                }

                Row {
                    spacing: 4
                    Text {
                        text: Qt.formatDateTime(SystemService.now, "HH:mm")
                        font.family: Theme.fontSans
                        font.pixelSize: 48
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }
                    Text {
                        text: Qt.formatDateTime(SystemService.now, "ss")
                        font.family: Theme.fontMono
                        font.pixelSize: 16
                        font.weight: Font.Medium
                        color: Theme.textMuted
                        anchors.baseline: parent.children[0].baseline
                    }
                }

                Text {
                    text: Qt.formatDateTime(SystemService.now, "dddd, MMMM d")
                    font.family: Theme.fontSans
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Theme.textSecondary
                }
            }
        }

        // 2. WEATHER & ATMOSPHERE WIDGET
        GlassCard {
            width: parent.width
            height: 112
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: SystemService.refreshWeather()
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 14

                Rectangle {
                    width: 58
                    height: 58
                    radius: 16
                    color: Theme.accentSoft
                    border.width: 1
                    border.color: Theme.accentBorder

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: SystemService.weatherIcon
                        size: 32
                        color: Theme.accent
                    }
                }

                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    Row {
                        spacing: 8
                        Text {
                            text: SystemService.weatherTemp
                            font.family: Theme.fontSans
                            font.pixelSize: 28
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                        }
                        Text {
                            text: SystemService.weatherCity
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Text {
                        text: SystemService.weatherDesc
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                        width: parent.width
                    }

                    Row {
                        spacing: 10
                        Text {
                            text: "Feels " + SystemService.weatherFeels
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: Theme.textMuted
                        }
                        Text {
                            text: "Hum " + SystemService.weatherHumidity
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }

        // 3. ANTIGRAVITY GEMINI QUOTA INDICATOR WIDGET (CONCENTRIC DUAL RING)
        GlassCard {
            id: quotaCard
            width: parent.width
            height: 184
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            readonly property color weeklyColor: SystemService.geminiWeeklyFraction <= 0.20
                ? Theme.red
                : (SystemService.geminiWeeklyFraction <= 0.50 ? Theme.amber : Theme.accent)
            readonly property color fiveHColor: SystemService.gemini5hFraction <= 0.20
                ? Theme.red
                : (SystemService.gemini5hFraction <= 0.50 ? Theme.amber : Theme.cyan)

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: SystemService.refreshAgyQuota()
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    MaterialIcon {
                        icon: "auto_awesome"
                        size: 15
                        color: Theme.accent
                    }

                    Text {
                        text: "Antigravity Quota"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        implicitWidth: quotaStatusRow.implicitWidth + 12
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        color: quotaRefreshMouse.containsMouse ? Theme.glassTileHover : Theme.glassTile
                        border.width: 1
                        border.color: SystemService.agyQuotaError !== "" ? Theme.red : Theme.glassBorder

                        Row {
                            id: quotaStatusRow
                            anchors.centerIn: parent
                            spacing: 4

                            MaterialIcon {
                                id: quotaRefreshIcon
                                icon: "refresh"
                                size: 12
                                color: SystemService.agyQuotaLoading
                                    ? Theme.accent
                                    : (SystemService.agyQuotaError !== "" ? Theme.red : Theme.textSecondary)
                                anchors.verticalCenter: parent.verticalCenter

                                RotationAnimation on rotation {
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: Animation.Infinite
                                    running: SystemService.agyQuotaLoading
                                    onStopped: quotaRefreshIcon.rotation = 0
                                }
                            }

                            Text {
                                text: SystemService.agyQuotaLoading
                                    ? "Sync"
                                    : (SystemService.agyQuotaError !== ""
                                        ? "Retry"
                                        : (SystemService.agyQuotaUpdated !== "" ? SystemService.agyQuotaUpdated : "—"))
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                color: SystemService.agyQuotaError !== "" ? Theme.red : Theme.textSecondary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: quotaRefreshMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: SystemService.refreshAgyQuota()
                        }
                    }
                }

                // Loaded Gemini concentric rings (outer: Weekly, inner: 5-Hour) + legend
                RowLayout {
                    visible: SystemService.agyQuotaLoaded
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 14

                    // Concentric dual ring
                    Item {
                        id: concentricRings
                        Layout.preferredWidth: 124
                        Layout.preferredHeight: 124
                        Layout.alignment: Qt.AlignVCenter

                        property real animatedWeekly: SystemService.geminiWeeklyFraction
                        property real animated5h: SystemService.gemini5hFraction
                        readonly property real weeklyPace: SystemService.geminiWeeklyPace

                        Behavior on animatedWeekly {
                            NumberAnimation { duration: 520; easing.type: Easing.OutCubic }
                        }
                        Behavior on animated5h {
                            NumberAnimation { duration: 520; easing.type: Easing.OutCubic }
                        }

                        onAnimatedWeeklyChanged: quotaCanvas.requestPaint()
                        onAnimated5hChanged: quotaCanvas.requestPaint()
                        onWeeklyPaceChanged: quotaCanvas.requestPaint()
                        onVisibleChanged: if (visible) quotaCanvas.requestPaint()

                        Connections {
                            target: quotaCard
                            function onWeeklyColorChanged() { quotaCanvas.requestPaint(); }
                            function onFiveHColorChanged() { quotaCanvas.requestPaint(); }
                        }

                        Canvas {
                            id: quotaCanvas
                            anchors.fill: parent
                            antialiasing: true

                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.clearRect(0, 0, width, height);
                                const cx = width / 2;
                                const cy = height / 2;
                                const start = -Math.PI / 2;

                                const outerStroke = 9.5;
                                const outerR = Math.min(cx, cy) - outerStroke / 2 - 2;
                                const innerStroke = 7.5;
                                const innerR = outerR - outerStroke / 2 - 5.0 - innerStroke / 2;

                                // Outer track (Weekly)
                                ctx.beginPath();
                                ctx.arc(cx, cy, outerR, 0, Math.PI * 2);
                                ctx.strokeStyle = "rgba(255, 255, 255, 0.10)";
                                ctx.lineWidth = outerStroke;
                                ctx.lineCap = "round";
                                ctx.stroke();

                                // Outer arc (Weekly)
                                const wv = Math.max(0, Math.min(1, concentricRings.animatedWeekly));
                                if (wv > 0.001) {
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, outerR, start, start + Math.max(0.02, wv) * Math.PI * 2);
                                    ctx.strokeStyle = quotaCard.weeklyColor.toString();
                                    ctx.lineWidth = outerStroke;
                                    ctx.lineCap = "round";
                                    ctx.stroke();
                                }

                                // Weekly pace strip (time remaining / 7 days)
                                const pace = concentricRings.weeklyPace;
                                if (pace >= 0) {
                                    const pa = start + pace * Math.PI * 2;
                                    const r0 = outerR - outerStroke / 2 - 1.0;
                                    const r1 = outerR + outerStroke / 2 + 1.0;
                                    const cosA = Math.cos(pa);
                                    const sinA = Math.sin(pa);

                                    ctx.beginPath();
                                    ctx.moveTo(cx + cosA * r0, cy + sinA * r0);
                                    ctx.lineTo(cx + cosA * r1, cy + sinA * r1);
                                    ctx.strokeStyle = "rgba(0, 0, 0, 0.45)";
                                    ctx.lineWidth = 3.6;
                                    ctx.lineCap = "round";
                                    ctx.stroke();

                                    ctx.beginPath();
                                    ctx.moveTo(cx + cosA * r0, cy + sinA * r0);
                                    ctx.lineTo(cx + cosA * r1, cy + sinA * r1);
                                    ctx.strokeStyle = "rgba(255, 255, 255, 0.95)";
                                    ctx.lineWidth = 2.0;
                                    ctx.lineCap = "round";
                                    ctx.stroke();
                                }

                                // Inner track (5 Hour)
                                ctx.beginPath();
                                ctx.arc(cx, cy, innerR, 0, Math.PI * 2);
                                ctx.strokeStyle = "rgba(255, 255, 255, 0.08)";
                                ctx.lineWidth = innerStroke;
                                ctx.lineCap = "round";
                                ctx.stroke();

                                // Inner arc (5 Hour)
                                const fv = Math.max(0, Math.min(1, concentricRings.animated5h));
                                if (fv > 0.001) {
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, innerR, start, start + Math.max(0.02, fv) * Math.PI * 2);
                                    ctx.strokeStyle = quotaCard.fiveHColor.toString();
                                    ctx.lineWidth = innerStroke;
                                    ctx.lineCap = "round";
                                    ctx.stroke();
                                }
                            }

                            Component.onCompleted: requestPaint()
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 1

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: SystemService.geminiWeeklyPercent + "%"
                                font.family: Theme.fontMono
                                font.pixelSize: 20
                                font.weight: Font.Bold
                                color: SystemService.geminiWeeklyFraction <= 0.20
                                    ? Theme.red
                                    : (SystemService.geminiWeeklyFraction <= 0.50 ? Theme.amber : Theme.textPrimary)
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "GEMINI"
                                font.family: Theme.fontSans
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.9
                                color: Theme.textMuted
                            }
                        }
                    }

                    // Legend for Outer (Weekly) & Inner (5 Hour)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 10

                        // Weekly row
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: quotaCard.weeklyColor
                                }

                                Text {
                                    text: "Weekly"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Theme.textSecondary
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: SystemService.geminiWeeklyPercent + "%"
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: SystemService.geminiWeeklyFraction <= 0.20
                                        ? Theme.red
                                        : (SystemService.geminiWeeklyFraction <= 0.50 ? Theme.amber : Theme.textPrimary)
                                }
                            }

                            Row {
                                Layout.leftMargin: 14
                                spacing: 3

                                MaterialIcon {
                                    icon: "schedule"
                                    size: 10
                                    color: Theme.textMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: SystemService.formatQuotaReset(
                                        SystemService.geminiWeeklyResetMs,
                                        SystemService.geminiWeeklyFraction
                                    )
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    color: Theme.textMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: Theme.glassBorder
                            opacity: 0.65
                        }

                        // 5 Hour row
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: quotaCard.fiveHColor
                                }

                                Text {
                                    text: "5 Hour"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Theme.textSecondary
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: SystemService.gemini5hPercent + "%"
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: SystemService.gemini5hFraction <= 0.20
                                        ? Theme.red
                                        : (SystemService.gemini5hFraction <= 0.50 ? Theme.amber : Theme.textPrimary)
                                }
                            }

                            Row {
                                Layout.leftMargin: 14
                                spacing: 3

                                MaterialIcon {
                                    icon: "schedule"
                                    size: 10
                                    color: Theme.textMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: SystemService.formatQuotaReset(
                                        SystemService.gemini5hResetMs,
                                        SystemService.gemini5hFraction
                                    )
                                    font.family: Theme.fontMono
                                    font.pixelSize: 10
                                    color: Theme.textMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }
                }

                // Loading / offline fallback
                Rectangle {
                    visible: !SystemService.agyQuotaLoaded
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radiusSm
                    color: Qt.rgba(0, 0, 0, 0.22)
                    border.width: 1
                    border.color: Theme.glassBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            icon: SystemService.agyQuotaLoading ? "hourglass_top" : "cloud_off"
                            size: 22
                            color: SystemService.agyQuotaLoading ? Theme.accent : Theme.textMuted
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: SystemService.agyQuotaLoading ? "Fetching quota..." : "Quota unavailable"
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: SystemService.agyQuotaLoading ? "Running agy usage" : "Click to retry"
                            font.family: Theme.fontSans
                            font.pixelSize: 10
                            color: Theme.textMuted
                        }
                    }
                }
            }
        }
    }

    // RIGHT WIDGET STACK: System Telemetry Rings + Now Playing Media + Wallpaper & Quick Actions
    Column {
        id: rightCol
        visible: ShellState.widgetsVisible
        anchors.right: parent.right
        anchors.top: parent.top
        width: 306
        spacing: 14

        // 4. SYSTEM TELEMETRY RINGS WIDGET
        GlassCard {
            width: parent.width
            height: 148
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    width: parent.width

                    Text {
                        text: "System Telemetry"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        visible: SystemService.cpuTemp > 0
                        implicitWidth: tempLabel.implicitWidth + 12
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        color: SystemService.cpuTemp >= 80 ? Qt.rgba(1, 0.39, 0.44, 0.25) : Theme.glassTile
                        border.width: 1
                        border.color: SystemService.cpuTemp >= 80 ? Theme.red : Theme.glassBorder

                        Text {
                            id: tempLabel
                            anchors.centerIn: parent
                            text: SystemService.cpuTemp + "°C"
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: SystemService.cpuTemp >= 80 ? Theme.red : Theme.textSecondary
                        }
                    }
                }

                RowLayout {
                    width: parent.width

                    CircularGauge {
                        Layout.fillWidth: true
                        value: SystemService.cpuUsage
                        label: "CPU"
                        icon: "memory"
                        ringColor: Theme.accent
                    }

                    CircularGauge {
                        Layout.fillWidth: true
                        value: SystemService.ramUsage
                        label: "RAM"
                        icon: "developer_board"
                        ringColor: Theme.purple
                    }

                    CircularGauge {
                        Layout.fillWidth: true
                        value: SystemService.diskUsage
                        label: "DISK"
                        icon: "hard_drive"
                        ringColor: Theme.cyan
                    }

                    CircularGauge {
                        Layout.fillWidth: true
                        value: SystemService.batteryPercent / 100.0
                        label: SystemService.batteryCharging ? "CHG" : "BAT"
                        icon: SystemService.batteryCharging ? "bolt" : "battery_std"
                        ringColor: SystemService.batteryPercent <= 20 ? Theme.red : Theme.green
                    }
                }
            }
        }

        // 5. NOW PLAYING MEDIA & AUDIO VISUALIZER WIDGET
        GlassCard {
            width: parent.width
            height: 132
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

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
                                active: ShellState.widgetsVisible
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
                                active: ShellState.widgetsVisible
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

        // 6. WALLPAPER GALLERY & WAYFIRE QUICK ACTIONS WIDGET
        GlassCard {
            width: parent.width
            height: 158
            widgetSurface: true
            radius: Theme.radiusLg
            backdrop: widgetBackdrop
            windowOffsetX: widgetLayer.margins.left
            windowOffsetY: widgetLayer.margins.top

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Wallpapers & Spaces"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "Space " + (WayfireService.currentX + 1) + "/" + WayfireService.gridWidth
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        color: Theme.accent
                    }
                }

                // Scrollable Wallpaper Thumbnails
                Flickable {
                    Layout.fillWidth: true
                    height: 62
                    contentWidth: wpStrip.implicitWidth
                    clip: true

                    Row {
                        id: wpStrip
                        spacing: 8

                        Repeater {
                            model: ShellState.wallpapers

                            ClippingRectangle {
                                id: wpThumb
                                required property string modelData
                                readonly property bool isCurrent: modelData === ShellState.currentWallpaper

                                width: 82
                                height: 56
                                radius: 10
                                color: Theme.glassTile
                                border.width: isCurrent ? 2 : 1
                                border.color: isCurrent ? Theme.accent : Theme.glassBorder

                                Image {
                                    anchors.fill: parent
                                    source: "file://" + wpThumb.modelData
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 164
                                    sourceSize.height: 112
                                    asynchronous: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.setWallpaper(wpThumb.modelData)
                                }
                            }
                        }
                    }
                }

                // Quick Wayfire Action Chips
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "Overview", ic: "view_cozy", act: "expo" },
                            { label: "Spread", ic: "grid_view", act: "scale" },
                            { label: "Shot", ic: "screenshot_region", act: "shot" }
                        ]

                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            height: 28
                            radius: Theme.radiusPill
                            color: qaMouse.containsMouse ? Theme.accentSoft : Theme.glassTile
                            border.width: 1
                            border.color: qaMouse.containsMouse ? Theme.accentBorder : Theme.glassBorder

                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                MaterialIcon {
                                    icon: modelData.ic
                                    size: 14
                                    color: qaMouse.containsMouse ? Theme.accent : Theme.textPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: modelData.label
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: Theme.textPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: qaMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.act === "expo") WayfireService.toggleExpo();
                                    else if (modelData.act === "scale") WayfireService.toggleScale();
                                    else Quickshell.execDetached([ShellState.homeDir + "/.local/bin/wf-screenshot", "area"]);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
