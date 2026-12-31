import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../services"
import "../components"

// Native Wayland ext-session-lock-v1 Material Glass Lock Screen.
// Features Liquid Glass shader cards over blurred wallpaper, a circular Material 3 CAVA
// music visualizer, lock-scoped Antigravity agent status (persisting completions that happen
// while locked without showing agents that finished prior to locking), and PAM authentication.
WlSessionLock {
    id: sessionLock

    locked: LockState.locked
    onSecureChanged: LockState.secure = secure

    surface: Component {
        WlSessionLockSurface {
            id: lockSurface

            color: "#0b0d14"

            readonly property bool hasMedia: SystemService.hasActiveMedia && SystemService.mediaTitle !== "Nothing Playing"
            readonly property bool hasAgents: LockState.hasLockAgents
            readonly property bool showBothWidgets: hasMedia && hasAgents

            property real _mediaPosSec: 0.0
            property double _nowTickMs: Date.now()
            property real _lastGraceMouseX: -1
            property real _lastGraceMouseY: -1
            property real _entryAlpha: 0.0
            property real _entryScale: 1.03

            function _syncMediaPos() {
                const p = SystemService.activePlayer;
                if (p && p.positionSupported && p.position >= 0) {
                    _mediaPosSec = p.position;
                } else {
                    _mediaPosSec = 0.0;
                }
            }

            function _formatMediaTime(sec) {
                const s = Math.max(0, Math.floor(sec || 0));
                const m = Math.floor(s / 60);
                const r = s % 60;
                return m + ":" + (r < 10 ? ("0" + r) : String(r));
            }

            function _formatElapsed(ms) {
                const s = Math.max(0, Math.floor((ms || 0) / 1000));
                if (s < 60) return s + "s";
                const m = Math.floor(s / 60);
                const r = s % 60;
                if (m < 60) return m + "m " + (r < 10 ? ("0" + r) : String(r)) + "s";
                const h = Math.floor(m / 60);
                const rm = m % 60;
                return h + "h " + rm + "m";
            }

            function _refocusInput() {
                pwInput.forceActiveFocus();
            }

            Component.onCompleted: {
                _syncMediaPos();
                entryAnim.restart();
                focusRestoreTimer.restart();
            }

            ParallelAnimation {
                id: entryAnim
                NumberAnimation { target: lockSurface; property: "_entryAlpha"; from: 0.0; to: 1.0; duration: 320; easing.type: Easing.OutCubic }
                NumberAnimation { target: lockSurface; property: "_entryScale"; from: 1.03; to: 1.0; duration: 380; easing.type: Easing.OutCubic }
            }

            Timer {
                id: focusRestoreTimer
                interval: 60
                repeat: false
                onTriggered: lockSurface._refocusInput()
            }

            // Smooth playback progress polling (only active while locked & music playing)
            Timer {
                interval: 450
                repeat: true
                running: LockState.locked && lockSurface.hasMedia && SystemService.mediaPlaying
                onTriggered: lockSurface._syncMediaPos()
            }

            // 1s elapsed ticker (only active while locked & at least one agent is actively running)
            Timer {
                interval: 1000
                repeat: true
                running: LockState.locked && LockState.activeAgentCount > 0
                onTriggered: lockSurface._nowTickMs = Date.now()
            }

            Connections {
                target: SystemService
                function onMediaTitleChanged() { lockSurface._syncMediaPos(); }
                function onMediaPlayingChanged() { lockSurface._syncMediaPos(); }
                function onActivePlayerChanged() { lockSurface._syncMediaPos(); }
            }

            // Offscreen wallpaper shader backdrop for Liquid Glass cards inside WlSessionLockSurface
            LiquidGlassBackdrop {
                id: lockBackdrop
                targetScreen: lockSurface.screen
                useScreencopy: false
                surfaceNamespace: ""
                suspended: !LockState.locked
            }

            // Root visual container
            Item {
                id: stage
                anchors.fill: parent
                opacity: lockSurface._entryAlpha
                scale: lockSurface._entryScale

                // -------------------------------------------------------------
                // 1. BLURRED WALLPAPER BACKDROP + CINEMATIC SCRIM
                // -------------------------------------------------------------
                Rectangle {
                    anchors.fill: parent
                    color: "#0b0d14"
                }

                Image {
                    id: rawWp
                    anchors.fill: parent
                    source: ShellState.currentWallpaper !== "" ? ("file://" + ShellState.currentWallpaper) : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: false
                    cache: true
                    smooth: true
                    visible: false
                }

                MultiEffect {
                    anchors.fill: parent
                    source: rawWp
                    visible: rawWp.status === Image.Ready
                    blurEnabled: true
                    blur: 0.72
                    blurMax: 48
                    saturation: 0.14
                    brightness: Theme.isLight ? -0.18 : -0.22
                    autoPaddingEnabled: false
                }

                // Subtle dark cinematic vignette for reliable hero clock & username contrast in both Dark & Light modes
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(0.03, 0.04, 0.07, 0.46) }
                        GradientStop { position: 0.45; color: Qt.rgba(0.03, 0.04, 0.07, 0.24) }
                        GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.04, 0.07, 0.58) }
                    }
                }

                // Background pointer catcher: re-focuses password input on click & handles idle grace unlock
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        if (!LockState.tryGraceUnlock()) {
                            lockSurface._refocusInput();
                        }
                    }
                    onPositionChanged: mouse => {
                        if (!LockState.graceActive) return;
                        if (lockSurface._lastGraceMouseX < 0) {
                            lockSurface._lastGraceMouseX = mouse.x;
                            lockSurface._lastGraceMouseY = mouse.y;
                            return;
                        }
                        const dx = mouse.x - lockSurface._lastGraceMouseX;
                        const dy = mouse.y - lockSurface._lastGraceMouseY;
                        if ((dx * dx + dy * dy) > 256) {
                            LockState.tryGraceUnlock();
                        }
                    }
                }

                // -------------------------------------------------------------
                // 2. TOP STATUS STRIP (Weather left · Network + Battery right)
                // -------------------------------------------------------------
                RowLayout {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 22
                    anchors.leftMargin: 28
                    anchors.rightMargin: 28

                    // Left: Compact Weather Pill (if loaded)
                    GlassCard {
                        visible: SystemService.weatherLoaded
                        width: weatherRow.implicitWidth + 24
                        height: 32
                        radius: 16
                        backdrop: lockBackdrop

                        Row {
                            id: weatherRow
                            anchors.centerIn: parent
                            spacing: 6

                            MaterialIcon {
                                icon: SystemService.weatherIcon
                                size: 15
                                color: Theme.m3Primary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: SystemService.weatherTemp + "  ·  " + SystemService.weatherDesc
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Right: Compact System Status Pill (Network + Battery + Lock)
                    GlassCard {
                        width: statusRow.implicitWidth + 26
                        height: 32
                        radius: 16
                        backdrop: lockBackdrop

                        Row {
                            id: statusRow
                            anchors.centerIn: parent
                            spacing: 12

                            Row {
                                spacing: 5
                                anchors.verticalCenter: parent.verticalCenter
                                MaterialIcon {
                                    icon: SystemService.ethernetConnected
                                        ? "settings_ethernet"
                                        : (SystemService.wifiSsid !== "" ? "wifi" : "wifi_off")
                                    size: 15
                                    color: (SystemService.ethernetConnected || SystemService.wifiSsid !== "")
                                        ? Theme.textPrimary
                                        : Theme.textMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    visible: SystemService.wifiSsid !== "" && !SystemService.ethernetConnected
                                    text: SystemService.wifiSsid
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: Theme.textSecondary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Row {
                                visible: SystemService.hasBattery
                                spacing: 4
                                anchors.verticalCenter: parent.verticalCenter
                                MaterialIcon {
                                    icon: SystemService.batteryIcon()
                                    size: 16
                                    color: SystemService.batteryCharging
                                        ? Theme.green
                                        : (SystemService.batteryPercent <= 15 ? Theme.red : Theme.textPrimary)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: SystemService.batteryPercent + "%"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    color: Theme.textPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MaterialIcon {
                                icon: LockState.graceActive ? "lock_open" : "lock"
                                size: 14
                                color: LockState.graceActive ? Theme.m3Tertiary : Theme.m3Primary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }

                // -------------------------------------------------------------
                // 3. HERO DATE & CLOCK
                // -------------------------------------------------------------
                Column {
                    id: heroClock
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: Math.max(66, Math.round(lockSurface.height * 0.088))
                    spacing: 2

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(SystemService.now, "dddd, MMMM d")
                        font.family: Theme.fontSans
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                        color: Qt.rgba(1, 1, 1, 0.88)
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.35)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(SystemService.now, ShellConfig.clockUse12Hour ? "h:mm" : "HH:mm")
                        font.family: ShellConfig.clockFontFamily !== "" ? ShellConfig.clockFontFamily : Theme.fontSans
                        font.pixelSize: Math.max(76, Math.min(104, Math.round(lockSurface.height * 0.105)))
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        font.letterSpacing: -2.0
                        color: "#ffffff"
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.38)
                    }
                }

                // -------------------------------------------------------------
                // 4. CENTER DYNAMIC WIDGETS (Music Circular Visualizer + Antigravity)
                // -------------------------------------------------------------
                Row {
                    id: widgetsRow
                    visible: lockSurface.hasMedia || lockSurface.hasAgents
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 24
                    spacing: 18

                    // 4A. MUSIC WIDGET WITH CIRCULAR M3 VISUALIZER
                    GlassCard {
                        id: musicLockCard
                        visible: lockSurface.hasMedia
                        width: Math.min(410, Math.round(lockSurface.width * (lockSurface.showBothWidgets ? 0.44 : 0.56)))
                        height: 204
                        radius: Theme.radiusXl
                        backdrop: lockBackdrop

                        readonly property real trackLen: SystemService.mediaLength
                        readonly property real trackProg: trackLen > 0
                            ? Math.max(0.0, Math.min(1.0, lockSurface._mediaPosSec / trackLen))
                            : 0.0

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 20
                            anchors.topMargin: 16
                            anchors.bottomMargin: 16
                            spacing: 16

                            CircularAudioVisualizer {
                                id: lockCircularViz
                                Layout.alignment: Qt.AlignVCenter
                                size: 166
                                artSize: 90
                                artUrl: SystemService.mediaArtUrl
                                playing: SystemService.mediaPlaying
                                active: LockState.locked && musicLockCard.visible
                                progress: musicLockCard.trackProg
                                spectrum: IslandService.expandedSpectrum
                                spectrumActive: IslandService.expandedSpectrumActive
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8

                                Item { Layout.fillHeight: true }

                                // Player badge pill
                                Rectangle {
                                    visible: SystemService.activePlayer && (SystemService.activePlayer.identity || "") !== ""
                                    implicitWidth: playerTagRow.implicitWidth + 14
                                    implicitHeight: 22
                                    radius: 11
                                    color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, Theme.isLight ? 0.16 : 0.20)
                                    border.width: 1
                                    border.color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.30)

                                    Row {
                                        id: playerTagRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        MaterialIcon {
                                            icon: "graphic_eq"
                                            size: 12
                                            color: Theme.m3Primary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: SystemService.activePlayer ? (SystemService.activePlayer.identity || "Music") : "Music"
                                            font.family: Theme.fontSans
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            color: Theme.m3Primary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }

                                // Track title & artist
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    MarqueeText {
                                        Layout.fillWidth: true
                                        height: 22
                                        text: SystemService.mediaTitle
                                        maxChars: 16
                                        fontFamily: Theme.fontSans
                                        fontPixelSize: 15
                                        fontWeight: Font.Bold
                                        color: Theme.textPrimary
                                        active: LockState.locked && musicLockCard.visible
                                    }

                                    MarqueeText {
                                        Layout.fillWidth: true
                                        height: 18
                                        text: SystemService.mediaArtist !== ""
                                            ? SystemService.mediaArtist
                                            : (SystemService.mediaAlbum !== "" ? SystemService.mediaAlbum : "Playing")
                                        maxChars: 20
                                        fontFamily: Theme.fontSans
                                        fontPixelSize: 12
                                        fontWeight: Font.Medium
                                        color: Theme.textSecondary
                                        active: LockState.locked && musicLockCard.visible
                                    }
                                }

                                // Track elapsed / total timestamps
                                RowLayout {
                                    Layout.fillWidth: true
                                    visible: musicLockCard.trackLen > 0

                                    Text {
                                        text: lockSurface._formatMediaTime(lockSurface._mediaPosSec)
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        color: Theme.m3Primary
                                    }
                                    Text {
                                        text: "/"
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        color: Theme.textMuted
                                    }
                                    Text {
                                        text: lockSurface._formatMediaTime(musicLockCard.trackLen)
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        color: Theme.textMuted
                                    }
                                    Item { Layout.fillWidth: true }
                                }

                                // Tactile M3 Playback Controls
                                Row {
                                    spacing: 10
                                    Layout.topMargin: 2

                                    Repeater {
                                        model: [
                                            { ic: "skip_previous", act: "prev" },
                                            { ic: SystemService.mediaPlaying ? "pause" : "play_arrow", act: "toggle" },
                                            { ic: "skip_next", act: "next" }
                                        ]

                                        Rectangle {
                                            required property var modelData
                                            readonly property bool isMain: modelData.act === "toggle"
                                            width: isMain ? 42 : 34
                                            height: isMain ? 42 : 34
                                            anchors.verticalCenter: parent.verticalCenter
                                            radius: width * 0.5
                                            color: isMain
                                                ? (mBtnM.containsMouse ? Qt.lighter(Theme.m3Primary, 1.08) : Theme.m3Primary)
                                                : (mBtnM.containsMouse ? Theme.glassTileHover : Theme.glassTile)
                                            border.width: isMain ? 0 : 1
                                            border.color: mBtnM.containsMouse ? Theme.glassBorderStrong : Theme.glassBorder

                                            Behavior on color { ColorAnimation { duration: 140 } }

                                            MaterialIcon {
                                                anchors.centerIn: parent
                                                icon: modelData.ic
                                                size: isMain ? 22 : 18
                                                filled: true
                                                color: isMain ? Theme.m3OnPrimary : Theme.textPrimary
                                            }

                                            MouseArea {
                                                id: mBtnM
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const p = SystemService.activePlayer;
                                                    if (p) {
                                                        if (modelData.act === "prev") p.previous();
                                                        else if (modelData.act === "next") p.next();
                                                        else p.togglePlaying();
                                                    }
                                                    lockSurface._refocusInput();
                                                }
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }
                    }

                    // 4B. ANTIGRAVITY AGENT STATUS WIDGET
                    // Shown ONLY for agents active when locked (or started while locked),
                    // persisting cleanly as "Done" if they finish before unlock.
                    GlassCard {
                        id: agyLockCard
                        visible: lockSurface.hasAgents
                        width: Math.min(410, Math.round(lockSurface.width * (lockSurface.showBothWidgets ? 0.44 : 0.56)))
                        height: Math.max(204, Math.min(276, agyCardContent.implicitHeight + 32))
                        radius: Theme.radiusXl
                        backdrop: lockBackdrop

                        readonly property string headerStatusText: {
                            const act = LockState.activeAgentCount;
                            const done = LockState.doneAgentCount;
                            if (act > 0 && done > 0) return act + " running · " + done + " done";
                            if (act > 0) return act === 1 ? "Running" : (act + " running");
                            return done === 1 ? "Done" : (done + " done");
                        }

                        readonly property bool allDone: LockState.activeAgentCount === 0 && LockState.doneAgentCount > 0

                        ColumnLayout {
                            id: agyCardContent
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 16
                            spacing: 10

                            // Card Header: Antigravity Logo + Title + Summary Badge
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 9

                                Rectangle {
                                    width: 28
                                    height: 28
                                    radius: 14
                                    color: agyLockCard.allDone
                                        ? Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.20)
                                        : Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.20)
                                    border.width: 1
                                    border.color: agyLockCard.allDone
                                        ? Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.36)
                                        : Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.34)

                                    AntigravityLogo {
                                        anchors.centerIn: parent
                                        size: 16
                                        baseColor: agyLockCard.allDone ? Theme.green : Theme.m3Primary
                                    }
                                }

                                Text {
                                    text: "Antigravity"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    color: Theme.textPrimary
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    implicitWidth: badgeRow.implicitWidth + 14
                                    implicitHeight: 22
                                    radius: 11
                                    color: agyLockCard.allDone
                                        ? Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, Theme.isLight ? 0.16 : 0.20)
                                        : Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, Theme.isLight ? 0.16 : 0.20)
                                    border.width: 1
                                    border.color: agyLockCard.allDone
                                        ? Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.38)
                                        : Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.32)

                                    Row {
                                        id: badgeRow
                                        anchors.centerIn: parent
                                        spacing: 5

                                        MaterialIcon {
                                            icon: agyLockCard.allDone ? "check_circle" : "neurology"
                                            size: 12
                                            filled: agyLockCard.allDone
                                            color: agyLockCard.allDone ? Theme.green : Theme.m3Primary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: agyLockCard.headerStatusText
                                            font.family: Theme.fontSans
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            color: agyLockCard.allDone ? Theme.green : Theme.m3Primary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }
                            }

                            // Agent Rows (up to 3 visible cleanly)
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: LockState.lockAgentItems.slice(0, 3)

                                    Rectangle {
                                        id: agRow
                                        required property var modelData
                                        readonly property bool isDone: !!modelData.isDone
                                        readonly property bool isError: modelData.outcome === "error"
                                        readonly property bool needsInput: modelData.outcome === "needs_input"
                                        readonly property color rowAccent: isError
                                            ? Theme.m3Error
                                            : (isDone ? Theme.green : (needsInput ? Theme.m3Tertiary : Theme.m3Primary))

                                        Layout.fillWidth: true
                                        implicitHeight: agRowCol.implicitHeight + 18
                                        radius: 14
                                        color: Qt.rgba(rowAccent.r, rowAccent.g, rowAccent.b, isDone ? (Theme.isLight ? 0.12 : 0.14) : (Theme.isLight ? 0.09 : 0.11))
                                        border.width: 1
                                        border.color: Qt.rgba(rowAccent.r, rowAccent.g, rowAccent.b, isDone ? 0.34 : 0.24)

                                        ColumnLayout {
                                            id: agRowCol
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 10
                                            spacing: 5

                                            // Top line: Status icon/spinner + Workspace · Model + Elapsed/Done time
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 7

                                                Item {
                                                    width: 18
                                                    height: 18
                                                    Layout.alignment: Qt.AlignVCenter

                                                    MaterialIcon {
                                                        visible: agRow.isDone || agRow.isError
                                                        anchors.centerIn: parent
                                                        icon: agRow.isError ? "error" : "check_circle"
                                                        size: 17
                                                        filled: true
                                                        color: agRow.rowAccent
                                                    }

                                                    IslandCircularProgress {
                                                        visible: !agRow.isDone && !agRow.isError
                                                        anchors.centerIn: parent
                                                        active: visible && LockState.locked
                                                        size: 17
                                                        strokeWidth: 2.3
                                                        value: agRow.modelData.stepsPercent || 0.0
                                                        indeterminate: (agRow.modelData.stepsTotal || 0) === 0
                                                        working: !agRow.needsInput
                                                        trackColor: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, 0.14)
                                                        fillColor: agRow.rowAccent
                                                    }
                                                }

                                                Text {
                                                    text: agRow.modelData.workspace || "Antigravity"
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 12
                                                    font.weight: Font.Bold
                                                    color: Theme.textPrimary
                                                    elide: Text.ElideRight
                                                    Layout.maximumWidth: 150
                                                }

                                                Text {
                                                    visible: (agRow.modelData.model || "") !== ""
                                                    text: "·  " + agRow.modelData.model
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                    color: Theme.textSecondary
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                Item {
                                                    visible: (agRow.modelData.model || "") === ""
                                                    Layout.fillWidth: true
                                                }

                                                Text {
                                                    text: {
                                                        if (agRow.isDone) {
                                                            const tStr = agRow.modelData.finishedAtMs > 0
                                                                ? Qt.formatTime(new Date(agRow.modelData.finishedAtMs), "HH:mm")
                                                                : "";
                                                            if (agRow.modelData.durationMs > 0) {
                                                                return (agRow.isError ? "Error · " : "Done · ") + lockSurface._formatElapsed(agRow.modelData.durationMs);
                                                            }
                                                            return agRow.isError ? ("Error" + (tStr ? " · " + tStr : "")) : ("Done" + (tStr ? " · " + tStr : ""));
                                                        }
                                                        if (agRow.modelData.startedAtMs > 0) {
                                                            return lockSurface._formatElapsed(lockSurface._nowTickMs - agRow.modelData.startedAtMs);
                                                        }
                                                        return agRow.needsInput ? "Needs input" : "Active";
                                                    }
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 11
                                                    font.weight: Font.DemiBold
                                                    font.features: ({ "tnum": 1 })
                                                    color: agRow.rowAccent
                                                }
                                            }

                                            // Thread Title
                                            Text {
                                                Layout.fillWidth: true
                                                text: agRow.modelData.title || "Antigravity task"
                                                font.family: Theme.fontSans
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                color: Theme.textPrimary
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                            }

                                            // Activity / Completion detail line
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                MaterialIcon {
                                                    icon: agRow.modelData.activityIcon || (agRow.isDone ? "task_alt" : "neurology")
                                                    size: 13
                                                    color: agRow.isDone ? agRow.rowAccent : Theme.textSecondary
                                                    Layout.alignment: Qt.AlignVCenter
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: {
                                                        if (agRow.isDone) {
                                                            if (agRow.isError && agRow.modelData.activitySecondary !== "") {
                                                                return agRow.modelData.activitySecondary;
                                                            }
                                                            if (agRow.modelData.stepsTotal > 0) {
                                                                return "Finished · " + agRow.modelData.stepsDone + "/" + agRow.modelData.stepsTotal + " steps completed";
                                                            }
                                                            return agRow.modelData.activityPrimary || "Completed while locked";
                                                        }
                                                        const p = agRow.modelData.activityPrimary || "Working…";
                                                        const s = agRow.modelData.activitySecondary || "";
                                                        return s !== "" ? (p + " — " + s) : p;
                                                    }
                                                    font.family: (!agRow.isDone && agRow.modelData.activityMono) ? Theme.fontMono : Theme.fontSans
                                                    font.pixelSize: 11
                                                    color: Theme.textSecondary
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 1
                                                }

                                                // Step ratio readout for active tasks with steps
                                                Text {
                                                    visible: !agRow.isDone && (agRow.modelData.stepsTotal || 0) > 0
                                                    text: agRow.modelData.stepsDone + "/" + agRow.modelData.stepsTotal
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 11
                                                    font.weight: Font.Bold
                                                    font.features: ({ "tnum": 1 })
                                                    color: Theme.textPrimary
                                                }
                                            }

                                            // Compact M3 step progress bar (shown when steps exist or done)
                                            IslandProgressBar {
                                                visible: (agRow.modelData.stepsTotal || 0) > 0 || !agRow.isDone
                                                Layout.fillWidth: true
                                                Layout.topMargin: 2
                                                barWidth: agRowCol.width
                                                barHeight: 4
                                                value: agRow.isDone ? 1.0 : (agRow.modelData.stepsPercent || 0.0)
                                                indeterminate: !agRow.isDone && (agRow.modelData.stepsTotal || 0) === 0
                                                active: LockState.locked && !agRow.isDone
                                                trackColor: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, 0.12)
                                                fillColor: agRow.rowAccent
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: LockState.lockAgentItems.length > 3
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "+" + (LockState.lockAgentItems.length - 3) + " more agent" + (LockState.lockAgentItems.length > 4 ? "s" : "")
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: Theme.textMuted
                                }
                            }
                        }
                    }
                }

                // -------------------------------------------------------------
                // 5. BOTTOM AUTH DOCK (Avatar + User Name + Liquid Glass Password Pill)
                // -------------------------------------------------------------
                Column {
                    id: authDock
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.max(40, Math.round(lockSurface.height * 0.055))
                    spacing: 10

                    // User Avatar + Name
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6

                        ClippingRectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 52
                            height: 52
                            radius: 26
                            color: Qt.rgba(Theme.m3PrimaryContainer.r, Theme.m3PrimaryContainer.g, Theme.m3PrimaryContainer.b, 0.75)
                            border.width: 2
                            border.color: Qt.rgba(1, 1, 1, 0.28)

                            Image {
                                anchors.fill: parent
                                visible: SystemService.avatarPath !== ""
                                source: SystemService.avatarPath !== "" ? ("file://" + SystemService.avatarPath) : ""
                                fillMode: Image.PreserveAspectCrop
                                smooth: true
                            }

                            MaterialIcon {
                                anchors.centerIn: parent
                                visible: SystemService.avatarPath === ""
                                icon: "person"
                                size: 26
                                color: Theme.m3OnPrimaryContainer
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: SystemService.realName !== "" ? SystemService.realName : SystemService.userName
                            font.family: Theme.fontSans
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            color: Qt.rgba(1, 1, 1, 0.94)
                            style: Text.Raised
                            styleColor: Qt.rgba(0, 0, 0, 0.35)
                        }
                    }

                    // Liquid Glass Password Field with Shake Feedback
                    Item {
                        id: pwShakeWrap
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 288
                        height: 46

                        property real shakeX: 0

                        Connections {
                            target: LockState
                            function onShakeSeqChanged() {
                                shakeAnim.restart();
                            }
                        }

                        SequentialAnimation {
                            id: shakeAnim
                            NumberAnimation { target: pwShakeWrap; property: "shakeX"; to: -10; duration: 55; easing.type: Easing.OutQuad }
                            NumberAnimation { target: pwShakeWrap; property: "shakeX"; to: 10; duration: 65; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: pwShakeWrap; property: "shakeX"; to: -7; duration: 60; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: pwShakeWrap; property: "shakeX"; to: 6; duration: 55; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: pwShakeWrap; property: "shakeX"; to: 0; duration: 55; easing.type: Easing.OutQuad }
                        }

                        GlassCard {
                            id: pwPill
                            x: pwShakeWrap.shakeX
                            width: parent.width
                            height: parent.height
                            radius: 23
                            backdrop: lockBackdrop

                            // Subtle state border highlight (blue while checking, red on error)
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: "transparent"
                                border.width: (LockState.authenticating || LockState.errorText !== "") ? 2 : 1
                                border.color: LockState.errorText !== ""
                                    ? Theme.m3Error
                                    : (LockState.authenticating ? Theme.m3Primary : Theme.glassBorder)
                                Behavior on border.color { ColorAnimation { duration: 180 } }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 8
                                spacing: 8

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        visible: pwInput.text.length === 0 && !LockState.authenticating
                                        text: LockState.graceActive ? "Move mouse or enter password" : "Enter password"
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        color: Theme.textMuted
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: LockState.authenticating
                                        text: "Unlocking…"
                                        font.family: Theme.fontSans
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        color: Theme.m3Primary
                                    }

                                    TextInput {
                                        id: pwInput
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        focus: true
                                        readOnly: LockState.authenticating
                                        echoMode: TextInput.Password
                                        passwordCharacter: "•"
                                        font.family: Theme.fontSans
                                        font.pixelSize: 15
                                        color: Theme.textPrimary
                                        selectionColor: Theme.m3Primary
                                        selectedTextColor: Theme.m3OnPrimary
                                        cursorVisible: !LockState.authenticating
                                        clip: true
                                        opacity: LockState.authenticating ? 0.0 : 1.0

                                        onTextEdited: {
                                            if (LockState.errorText !== "") LockState.errorText = "";
                                            LockState.passwordBuffer = text;
                                        }

                                        Keys.onPressed: event => {
                                            if (event.key === Qt.Key_MediaPlay || event.key === Qt.Key_MediaPause || event.key === Qt.Key_MediaTogglePlayPause) {
                                                if (SystemService.activePlayer) SystemService.activePlayer.togglePlaying();
                                                event.accepted = true;
                                                return;
                                            }
                                            if (event.key === Qt.Key_MediaNext) {
                                                if (SystemService.activePlayer) SystemService.activePlayer.next();
                                                event.accepted = true;
                                                return;
                                            }
                                            if (event.key === Qt.Key_MediaPrevious) {
                                                if (SystemService.activePlayer) SystemService.activePlayer.previous();
                                                event.accepted = true;
                                                return;
                                            }
                                            if (event.key === Qt.Key_Escape) {
                                                LockState.passwordBuffer = "";
                                                LockState.errorText = "";
                                                event.accepted = true;
                                                return;
                                            }
                                            if (LockState.tryGraceUnlock()) {
                                                event.accepted = true;
                                                return;
                                            }
                                        }

                                        Keys.onReturnPressed: LockState.submitPassword()
                                        Keys.onEnterPressed: LockState.submitPassword()

                                        Connections {
                                            target: LockState
                                            function onPasswordBufferChanged() {
                                                if (pwInput.text !== LockState.passwordBuffer) {
                                                    pwInput.text = LockState.passwordBuffer;
                                                }
                                            }
                                        }
                                    }
                                }

                                // Submit / Authenticating circular button
                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 15
                                    color: LockState.authenticating
                                        ? Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.22)
                                        : (pwInput.text.length > 0
                                            ? (subBtnM.containsMouse ? Qt.lighter(Theme.m3Primary, 1.08) : Theme.m3Primary)
                                            : Theme.glassTile)
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    MaterialIcon {
                                        anchors.centerIn: parent
                                        icon: LockState.authenticating ? "progress_activity" : "arrow_forward"
                                        size: 16
                                        color: LockState.authenticating
                                            ? Theme.m3Primary
                                            : (pwInput.text.length > 0 ? Theme.m3OnPrimary : Theme.textMuted)

                                        RotationAnimator on rotation {
                                            running: LockState.authenticating
                                            from: 0
                                            to: 360
                                            duration: 900
                                            loops: Animation.Infinite
                                        }
                                    }

                                    MouseArea {
                                        id: subBtnM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: LockState.submitPassword()
                                    }
                                }
                            }
                        }
                    }

                    // Error / Failed attempts feedback line (fixed height so layout never jumps)
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 288
                        height: 18

                        Text {
                            anchors.centerIn: parent
                            visible: LockState.errorText !== ""
                            text: LockState.failedAttempts > 1
                                ? (LockState.errorText + " (" + LockState.failedAttempts + ")")
                                : LockState.errorText
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.m3Error
                        }
                    }
                }
            }
        }
    }
}
