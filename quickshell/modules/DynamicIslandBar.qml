import QtQuick
import QtQuick.Effects
import Quickshell
import "../services"
import "../components"

// Compact Apple-style Dynamic Island pill embedded in the center of TopBar.
// Pitch black on dark mode / pure white on light mode with Material 3 accents.
Item {
    id: root

    // Emitted on click so TopBar can optionally trigger its bar glow
    signal activated(real centerX, real centerY)

    readonly property string mode: IslandService.compactMode
    readonly property var banner: IslandService.currentBanner
    readonly property bool hasBanner: banner !== null
    readonly property bool isMediaMode: mode === "media"
    readonly property bool isAgentMode: mode === "antigravity"

    // Strict high-contrast Dynamic Island palette (pitch black <-> pure white + M3 accents)
    property color islandBg: Theme.isLight ? "#ffffff" : "#000000"
    property color islandFg: Theme.isLight ? "#000000" : "#ffffff"
    Behavior on islandBg { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on islandFg { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }

    readonly property color islandFgMuted: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, 0.60)
    readonly property color islandTrack: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, 0.12)
    readonly property color islandBorder: Theme.isLight ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.07)

    // Left slot active whenever an activity OR a peek banner needs a left glyph
    readonly property bool showLeftSlot: hasBanner || isMediaMode || isAgentMode
    // Right slot active whenever an activity is active on the compact bar
    readonly property bool showRightSlot: isMediaMode || isAgentMode

    // Which left glyph to show (banner overrides temporarily)
    readonly property string leftKind: {
        if (hasBanner) {
            if (banner.kind === "media") return "art";
            if (banner.kind === "step") return "step_check";
            if (banner.kind === "done") return "orb_done";
            if (banner.kind === "question") return "question";
        }
        if (isMediaMode) return "art";
        if (isAgentMode) return "orb";
        return "none";
    }
    readonly property string effectiveArtUrl: (hasBanner && banner.kind === "media" && banner.artUrl !== "")
        ? banner.artUrl
        : SystemService.mediaArtUrl

    // Agent progress summary
    readonly property var agentSum: (AntigravityService.primaryAgent && AntigravityService.primaryAgent.stepsSummary)
        ? AntigravityService.primaryAgent.stepsSummary
        : null
    readonly property int agentStepsTotal: agentSum ? (agentSum.total || 0) : 0
    readonly property real agentStepsFrac: (agentSum && agentStepsTotal > 0)
        ? Math.max(0.0, Math.min(1.0, (agentSum.percent || 0) / 100.0))
        : 0.0

    // Compute target compact pill width (symmetric 20px left & right slots across both activities)
    readonly property real _padH: showLeftSlot || showRightSlot ? 7 : 13
    readonly property real _leftW: showLeftSlot ? 20 : 0
    readonly property real _rightW: showRightSlot ? 20 : 0
    readonly property real _gapL: showLeftSlot ? 8 : 0
    readonly property real _gapR: showRightSlot ? 8 : 0
    readonly property real _maxCenterW: Math.max(96, 360 - (_padH * 2 + _leftW + _rightW + _gapL + _gapR))
    readonly property real _activeBannerNaturalW: {
        if (!hasBanner) return 0;
        const activeSlot = _activeSlotIdx === 0 ? bannerSlotA : bannerSlotB;
        return Math.min(_maxCenterW, Math.max(76, activeSlot.naturalWidth + 6));
    }
    readonly property real _clockNaturalW: clockRow.implicitWidth + 2
    readonly property real _centerTargetW: hasBanner ? _activeBannerNaturalW : _clockNaturalW
    readonly property real targetPillWidth: Math.max(
        76,
        Math.min(360, Math.round(_padH * 2 + _leftW + _gapL + _centerTargetW + _gapR + _rightW))
    )

    // Spring-animated pill width, left/right glyph pop scales (staggered 60ms), & center slot vertical scroll
    property real _curWidth: targetPillWidth
    property var _wSpring: ({ x: 112, v: 0 })
    property real _leftScale: showLeftSlot ? 1.0 : 0.0
    property var _lSpring: ({ x: 0, v: 0 })
    property real _rightScale: showRightSlot ? 1.0 : 0.0
    property var _rSpring: ({ x: 0, v: 0 })
    property real _rightDelay: 0.0

    // Center slot vertical scroll state (0 = clock, 1 = slot A, 2 = slot B)
    property int _activeSlotIdx: 0   // 0 = A, 1 = B (which banner buffer is latest)
    property real _clockY: 0.0
    property real _clockOp: 1.0
    property var _clockYSp: ({ x: 0.0, v: 0.0 })
    property real _clockDelay: 0.0

    property real _slotAY: -16.0
    property real _slotAOp: 0.0
    property var _slotAYSp: ({ x: -16.0, v: 0.0 })
    property real _slotADelay: 0.0
    property var _slotAData: null

    property real _slotBY: -16.0
    property real _slotBOp: 0.0
    property var _slotBYSp: ({ x: -16.0, v: 0.0 })
    property real _slotBDelay: 0.0
    property var _slotBData: null

    property real _clockTargetY: 0.0
    property real _slotATargetY: -16.0
    property real _slotBTargetY: -16.0
    property bool _clockVisibleTarget: true
    property bool _slotAVisibleTarget: false
    property bool _slotBVisibleTarget: false

    // Art swap scale pop
    property real _artScale: 1.0
    property var _artSpring: ({ x: 1.0, v: 0.0 })
    property bool _animRunning: false

    // Sync width into IslandService so DynamicIslandExpanded starts from exact same rect
    onTargetPillWidthChanged: {
        IslandService.compactWidth = targetPillWidth;
        _animRunning = true;
    }
    onShowLeftSlotChanged: _animRunning = true
    onShowRightSlotChanged: {
        _rightDelay = showRightSlot ? 0.060 : 0.0;
        _animRunning = true;
    }
    onEffectiveArtUrlChanged: {
        if (effectiveArtUrl !== "") {
            _artSpring = { x: 0.82, v: 1.2 };
            _artScale = 0.82;
            _animRunning = true;
        }
    }

    Component.onCompleted: {
        _curWidth = targetPillWidth;
        _wSpring = { x: targetPillWidth, v: 0 };
        _lSpring = { x: showLeftSlot ? 1.0 : 0.0, v: 0 };
        _leftScale = _lSpring.x;
        _rSpring = { x: showRightSlot ? 1.0 : 0.0, v: 0 };
        _rightScale = _rSpring.x;
        IslandService.compactWidth = targetPillWidth;
    }

    // Handle peek banner transitions cleanly (clock -> banner, banner -> banner, banner -> clock)
    Connections {
        target: IslandService
        function onBannerSeqChanged() {
            const b = IslandService.currentBanner;
            const tr = IslandService.lastTransition;
            const travel = 16.0;

            if (b !== null) {
                const nextIdx = (root._activeSlotIdx === 0) ? 1 : 0;
                const prevIdx = root._activeSlotIdx;
                root._activeSlotIdx = nextIdx;

                if (nextIdx === 0) {
                    root._slotAData = b;
                    root._slotAYSp = { x: -travel, v: 0.0 };
                    root._slotAY = -travel;
                    root._slotATargetY = 0.0;
                    root._slotAVisibleTarget = true;
                    root._slotADelay = 0.040;
                } else {
                    root._slotBData = b;
                    root._slotBYSp = { x: -travel, v: 0.0 };
                    root._slotBY = -travel;
                    root._slotBTargetY = 0.0;
                    root._slotBVisibleTarget = true;
                    root._slotBDelay = 0.040;
                }

                if (tr === "banner_to_banner") {
                    // Outgoing banner continues scrolling DOWN & out
                    if (prevIdx === 0) {
                        root._slotATargetY = travel;
                        root._slotAVisibleTarget = false;
                        root._slotADelay = 0.0;
                    } else {
                        root._slotBTargetY = travel;
                        root._slotBVisibleTarget = false;
                        root._slotBDelay = 0.0;
                    }
                    root._clockTargetY = travel;
                    root._clockVisibleTarget = false;
                } else {
                    // Clock scrolls DOWN & out
                    root._clockTargetY = travel;
                    root._clockVisibleTarget = false;
                    root._clockDelay = 0.0;
                    if (prevIdx === 0) {
                        root._slotATargetY = travel;
                        root._slotAVisibleTarget = false;
                    } else {
                        root._slotBTargetY = travel;
                        root._slotBVisibleTarget = false;
                    }
                }
            } else {
                // Banner -> Clock: banner scrolls UP & out, clock scrolls UP from below
                root._slotATargetY = -travel;
                root._slotAVisibleTarget = false;
                root._slotADelay = 0.0;
                root._slotBTargetY = -travel;
                root._slotBVisibleTarget = false;
                root._slotBDelay = 0.0;

                root._clockYSp = { x: travel, v: 0.0 };
                root._clockY = travel;
                root._clockTargetY = 0.0;
                root._clockVisibleTarget = true;
                root._clockDelay = 0.040;
            }
            root._animRunning = true;
        }
    }

    FrameAnimation {
        running: root._animRunning
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;
            let moving = false;

            // Width spring (dockOpen when growing, dockClose when shrinking)
            const wTarget = root.targetPillWidth;
            const wSp = (wTarget >= root._wSpring.x) ? GlassPhysics.dockOpen(b) : GlassPhysics.dockClose();
            if (GlassPhysics.stepSpring(root._wSpring, wTarget, wSp.omega, wSp.zeta, dt)) moving = true;
            root._curWidth = Math.max(70, root._wSpring.x);

            // Left glyph pop spring
            const lTarget = root.showLeftSlot ? 1.0 : 0.0;
            const lSp = root.showLeftSlot ? GlassPhysics.dockIcon(b) : GlassPhysics.dockClose();
            if (GlassPhysics.stepSpring(root._lSpring, lTarget, lSp.omega, lSp.zeta, dt)) moving = true;
            root._leftScale = Math.max(0.0, root._lSpring.x);

            // Right glyph pop spring (60ms stagger on enter)
            const rTarget = root.showRightSlot ? 1.0 : 0.0;
            if (root._rightDelay > 0.0) {
                root._rightDelay = Math.max(0.0, root._rightDelay - dt);
                moving = true;
            } else {
                const rSp = root.showRightSlot ? GlassPhysics.dockIcon(b) : GlassPhysics.dockClose();
                if (GlassPhysics.stepSpring(root._rSpring, rTarget, rSp.omega, rSp.zeta, dt)) moving = true;
                root._rightScale = Math.max(0.0, root._rSpring.x);
            }

            // Album art swap pop spring
            if (Math.abs(root._artSpring.x - 1.0) > 0.001 || Math.abs(root._artSpring.v) > 0.005) {
                const aSp = GlassPhysics.dockIcon(b);
                if (GlassPhysics.stepSpring(root._artSpring, 1.0, aSp.omega, aSp.zeta, dt)) moving = true;
                root._artScale = Math.max(0.5, root._artSpring.x);
            } else {
                root._artScale = 1.0;
            }

            // Center slot vertical scroll springs (popoverOpenSlide)
            const slSp = GlassPhysics.popoverOpenSlide(b);

            if (root._clockDelay > 0.0) {
                root._clockDelay = Math.max(0.0, root._clockDelay - dt);
                moving = true;
            } else if (GlassPhysics.stepSpring(root._clockYSp, root._clockTargetY, slSp.omega, slSp.zeta, dt)) {
                moving = true;
            }
            root._clockY = root._clockYSp.x;
            const cOpTarget = root._clockVisibleTarget ? 1.0 : 0.0;
            root._clockOp += (cOpTarget - root._clockOp) * Math.min(1.0, dt * 18.0);
            if (Math.abs(cOpTarget - root._clockOp) > 0.005) moving = true;
            else root._clockOp = cOpTarget;

            if (root._slotADelay > 0.0) {
                root._slotADelay = Math.max(0.0, root._slotADelay - dt);
                moving = true;
            } else if (GlassPhysics.stepSpring(root._slotAYSp, root._slotATargetY, slSp.omega, slSp.zeta, dt)) {
                moving = true;
            }
            root._slotAY = root._slotAYSp.x;
            const aOpTarget = root._slotAVisibleTarget ? 1.0 : 0.0;
            root._slotAOp += (aOpTarget - root._slotAOp) * Math.min(1.0, dt * 18.0);
            if (Math.abs(aOpTarget - root._slotAOp) > 0.005) moving = true;
            else root._slotAOp = aOpTarget;

            if (root._slotBDelay > 0.0) {
                root._slotBDelay = Math.max(0.0, root._slotBDelay - dt);
                moving = true;
            } else if (GlassPhysics.stepSpring(root._slotBYSp, root._slotBTargetY, slSp.omega, slSp.zeta, dt)) {
                moving = true;
            }
            root._slotBY = root._slotBYSp.x;
            const bOpTarget = root._slotBVisibleTarget ? 1.0 : 0.0;
            root._slotBOp += (bOpTarget - root._slotBOp) * Math.min(1.0, dt * 18.0);
            if (Math.abs(bOpTarget - root._slotBOp) > 0.005) moving = true;
            else root._slotBOp = bOpTarget;

            if (!moving) root._animRunning = false;
        }
    }

    // Reserve exact footprint centered in TopBar
    implicitWidth: Math.round(_curWidth)
    implicitHeight: IslandService.compactHeight

    // Hide compact pill seamlessly while OverlayHost's DynamicIslandExpanded owns the morph
    opacity: IslandService.morphActive ? 0.0 : 1.0

    SpringDriver {
        id: pillSpring
        hovered: pillMouse.containsMouse && !IslandService.morphActive
        pressed: pillMouse.pressed && !IslandService.morphActive
        hoverScaleX: 1.04; hoverScaleY: 1.04
        pressScaleX: 0.95; pressScaleY: 0.95
    }

    Rectangle {
        id: pillSurface
        anchors.fill: parent
        radius: height * 0.5
        color: root.islandBg
        border.width: Theme.isLight ? 1 : 0
        border.color: root.islandBorder
        clip: true

        transform: Scale {
            xScale: pillSpring.scaleX
            yScale: pillSpring.scaleY
            origin.x: pillSurface.width * 0.5
            origin.y: pillSurface.height * 0.5
        }

        // Main pill MouseArea (underneath right visualizer so visualizer tap stays pause/play)
        MouseArea {
            id: pillMouse
            anchors.fill: parent
            enabled: !IslandService.morphActive
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    ShellState.togglePopover("calendar");
                } else {
                    IslandService.compactWidth = root.targetPillWidth;
                    root.activated(root.width * 0.5, root.height * 0.5);
                    ShellState.togglePopover("island");
                }
            }
        }

        // LEFT SLOT (20x20 glyph: circular album art, bouncy orb, or peek override icon)
        Item {
            id: leftSlot
            anchors.left: parent.left
            anchors.leftMargin: root._padH
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            visible: root._leftScale > 0.02
            opacity: Math.min(1.0, root._leftScale)
            scale: root._leftScale

            // Circular Album Art (20x20)
            Item {
                id: artBox
                anchors.centerIn: parent
                width: 20
                height: 20
                visible: root.leftKind === "art"
                scale: root._artScale

                Rectangle {
                    id: artMask
                    anchors.fill: parent
                    radius: width * 0.5
                    visible: false
                    layer.enabled: true
                }

                Rectangle {
                    anchors.fill: parent
                    radius: width * 0.5
                    color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.20)
                    visible: root.effectiveArtUrl === "" || artImg.status !== Image.Ready

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "music_note"
                        size: 12
                        color: Theme.m3Primary
                    }
                }

                Image {
                    id: artImg
                    anchors.fill: parent
                    source: root.effectiveArtUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    mipmap: true
                    visible: root.effectiveArtUrl !== "" && status === Image.Ready
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: artMask
                    }
                }
            }

            // Antigravity Levitating Orb loader
            IslandOrb {
                anchors.centerIn: parent
                size: 20
                visible: root.leftKind === "orb" || root.leftKind === "orb_done"
                active: visible && !IslandService.morphActive
                stateName: root.leftKind === "orb_done" ? "done" : AntigravityService.primaryOrbState
                surfaceFg: root.islandFg
            }

            // Step Completed Checkmark
            MaterialIcon {
                anchors.centerIn: parent
                visible: root.leftKind === "step_check"
                icon: "check_circle"
                size: 16
                color: Theme.m3Primary
            }

            // Question Pulsing Help Icon
            MaterialIcon {
                id: qIcon
                anchors.centerIn: parent
                visible: root.leftKind === "question"
                icon: "help"
                size: 16
                color: Theme.m3Tertiary

                SequentialAnimation on scale {
                    running: qIcon.visible && !IslandService.morphActive
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 1.22; duration: 520; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1.22; to: 1.0; duration: 520; easing.type: Easing.InOutSine }
                }
            }
        }

        // CENTER SLOT: Clock <-> Peek Banner vertical scroll viewport
        Item {
            id: centerViewport
            anchors.verticalCenter: parent.verticalCenter
            x: root._padH + (root.showLeftSlot ? (root._leftW + root._gapL) : 0)
            width: Math.max(40, pillSurface.width - root._padH * 2
                - (root.showLeftSlot ? (root._leftW + root._gapL) : 0)
                - (root.showRightSlot ? (root._rightW + root._gapR) : 0))
            height: 22
            clip: true

            // Clock readout
            Item {
                id: clockContainer
                anchors.horizontalCenter: parent.horizontalCenter
                width: clockRow.implicitWidth
                height: parent.height
                y: root._clockY
                opacity: root._clockOp
                visible: opacity > 0.01

                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        visible: ShellConfig.clockShowDate
                        text: Qt.formatDateTime(SystemService.now, ShellConfig.clockDateFormat)
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: root.islandFgMuted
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
                        font.pixelSize: Math.min(15, ShellConfig.clockFontSize)
                        font.weight: Font.DemiBold
                        font.letterSpacing: ShellConfig.clockLetterSpacing
                        font.features: ({ "tnum": 1 })
                        width: Math.ceil(Math.max(implicitWidth, clockTimeMetrics.advanceWidth))
                        horizontalAlignment: Text.AlignHCenter
                        color: root.islandFg
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Double-buffered peek banner slot component
            component PeekBannerRow: Item {
                id: slotItem
                property var dataObj: null
                property bool slotActive: false

                readonly property string primaryStr: dataObj ? (dataObj.title || "") : ""
                readonly property string secondaryStr: dataObj ? (dataObj.subtitle || "") : ""
                readonly property string combinedStr: secondaryStr !== ""
                    ? (primaryStr + "  ·  " + secondaryStr)
                    : primaryStr
                readonly property color primaryCol: (dataObj && dataObj.kind === "question")
                    ? Theme.m3Tertiary
                    : ((dataObj && dataObj.kind === "done") ? Theme.m3Primary : root.islandFg)

                TextMetrics {
                    id: fullMetrics
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    text: slotItem.combinedStr
                }
                readonly property real naturalWidth: fullMetrics.advanceWidth + 4

                anchors.left: parent.left
                anchors.right: parent.right
                height: parent.height

                MarqueeText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(parent.width, slotItem.naturalWidth)
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: parent.height
                    text: slotItem.combinedStr
                    fontFamily: Theme.fontSans
                    fontPixelSize: 12
                    fontWeight: Font.DemiBold
                    color: slotItem.primaryCol
                    speedPxPerSec: 36
                    pauseMs: 900
                    fadeWidth: 10
                    active: slotItem.slotActive && !IslandService.morphActive
                }
            }

            PeekBannerRow {
                id: bannerSlotA
                dataObj: root._slotAData
                slotActive: root._slotAVisibleTarget
                y: root._slotAY
                opacity: root._slotAOp
                visible: opacity > 0.01 && dataObj !== null
            }

            PeekBannerRow {
                id: bannerSlotB
                dataObj: root._slotBData
                slotActive: root._slotBVisibleTarget
                y: root._slotBY
                opacity: root._slotBOp
                visible: opacity > 0.01 && dataObj !== null
            }
        }

        // RIGHT SLOT (fixed 20x20: 4-bar faux visualizer for media; circular progress ring for Antigravity)
        Item {
            id: rightSlot
            anchors.right: parent.right
            anchors.rightMargin: root._padH
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            visible: root._rightScale > 0.02
            opacity: Math.min(1.0, root._rightScale)
            scale: root._rightScale

            // Media 4-bar faux visualizer (tap directly pauses/plays!)
            IslandFauxVisualizer {
                anchors.centerIn: parent
                visible: root.isMediaMode
                active: visible && !IslandService.morphActive
                playing: SystemService.mediaPlaying
                barColor: Theme.m3Primary
                pausedColor: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.34)
                clickable: !IslandService.morphActive
                onToggled: {
                    if (SystemService.activePlayer) {
                        SystemService.activePlayer.togglePlaying();
                    }
                }
            }

            // Antigravity circular task progress ring (same 20x20 footprint)
            IslandCircularProgress {
                anchors.centerIn: parent
                visible: root.isAgentMode
                active: visible && !IslandService.morphActive
                size: 18
                strokeWidth: 2.4
                value: root.agentStepsFrac
                indeterminate: root.agentStepsTotal === 0
                trackColor: root.islandTrack
                fillColor: (AntigravityService.primaryOrbState === "needs_input")
                    ? Theme.m3Tertiary
                    : ((AntigravityService.primaryOrbState === "error") ? Theme.m3Error : Theme.m3Primary)
            }
        }
    }
}
