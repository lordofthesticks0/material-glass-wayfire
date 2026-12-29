import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Window
import Quickshell
import Quickshell.Widgets
import "../services"
import "../components"

// Expanded Apple-style Dynamic Island mounted inside OverlayHost.
// Single-shape morph from the compact TopBar pill rect using GlassPhysics dual-axis springs.
// Pitch black on dark mode / pure white on light mode with Material 3 accents and soft drop shadow.
Item {
    id: root

    required property bool revealed

    // Stay mapped until collapse spring finishes settling back into the compact pill
    visible: ShellState.activePopover === "island" || _morphOpen > 0.004 || _animRunning

    onVisibleChanged: {
        IslandService.morphActive = visible;
        if (visible) {
            focusTrap.forceActiveFocus();
            _syncMediaPosition();
        }
    }

    Component.onDestruction: {
        IslandService.morphActive = false;
    }

    // Strict high-contrast palette (pitch black <-> pure white + M3 accents)
    property color islandBg: Theme.isLight ? "#ffffff" : "#000000"
    property color islandFg: Theme.isLight ? "#000000" : "#ffffff"
    Behavior on islandBg { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
    Behavior on islandFg { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }

    readonly property color islandFgMuted: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, 0.60)
    readonly property color islandFgDim: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, 0.42)
    readonly property color islandHairline: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, 0.12)
    readonly property color islandCardBg: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, 0.06)
    readonly property color islandChipBg: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, 0.10)
    readonly property color islandBorder: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, Theme.isLight ? 0.16 : 0.18)

    // Activity visibility & ordering
    readonly property bool hasMedia: IslandService.hasMedia
    readonly property bool hasAgents: IslandService.hasAgents
    readonly property bool hasActivity: hasAgents || hasMedia
    readonly property bool agentFirst: ShellConfig.islandCompactActivity !== "media"

    // Cached snapshots keep exiting sections visually intact during smooth fade-out
    property var _cachedAgent: null
    property string _cachedMediaTitle: ""
    property string _cachedMediaArtist: ""
    property string _cachedMediaAlbum: ""
    property string _cachedMediaArtUrl: ""
    property string _cachedMediaIdentity: ""

    function _refreshMediaCache() {
        if (root.hasMedia) {
            _cachedMediaTitle = SystemService.mediaTitle || "";
            _cachedMediaArtist = SystemService.mediaArtist || "";
            _cachedMediaAlbum = SystemService.mediaAlbum || "";
            _cachedMediaArtUrl = SystemService.mediaArtUrl || "";
            _cachedMediaIdentity = SystemService.mediaIdentity || "";
        }
    }

    Connections {
        target: AntigravityService
        function onPrimaryAgentChanged() {
            if (AntigravityService.primaryAgent) {
                root._cachedAgent = AntigravityService.primaryAgent;
            }
        }
    }

    Connections {
        target: SystemService
        function onMediaTitleChanged() { root._refreshMediaCache(); }
        function onMediaArtistChanged() { root._refreshMediaCache(); }
        function onMediaAlbumChanged() { root._refreshMediaCache(); }
        function onMediaArtUrlChanged() { root._refreshMediaCache(); }
        function onMediaIdentityChanged() { root._refreshMediaCache(); }
    }

    readonly property string effMediaTitle: hasMedia ? SystemService.mediaTitle : _cachedMediaTitle
    readonly property string effMediaArtist: hasMedia ? SystemService.mediaArtist : _cachedMediaArtist
    readonly property string effMediaAlbum: hasMedia ? SystemService.mediaAlbum : _cachedMediaAlbum
    readonly property string effMediaArtUrl: hasMedia ? SystemService.mediaArtUrl : _cachedMediaArtUrl
    readonly property string effMediaIdentity: hasMedia ? SystemService.mediaIdentity : _cachedMediaIdentity

    readonly property var primaryAgent: AntigravityService.primaryAgent || _cachedAgent
    readonly property var agentNow: AntigravityService.describeNow(primaryAgent)
    readonly property var agentSteps: (primaryAgent && Array.isArray(primaryAgent.steps)) ? primaryAgent.steps : []
    readonly property var agentStepsSum: (primaryAgent && primaryAgent.stepsSummary) ? primaryAgent.stepsSummary : null
    readonly property int agentDoneCount: agentStepsSum ? (agentStepsSum.done || 0) : 0
    readonly property int agentTotalCount: agentStepsSum ? (agentStepsSum.total || 0) : 0
    readonly property real agentPercentFrac: (agentStepsSum && agentTotalCount > 0)
        ? Math.max(0.0, Math.min(1.0, (agentStepsSum.percent || 0) / 100.0))
        : 0.0
    readonly property var activeSubagents: primaryAgent ? AntigravityService.subagentsFor(primaryAgent.conversationId) : []

    // Logical heights of persistent sections for smooth reorder & live resize
    readonly property real _agentSecH: (agentLoader.item && agentLoader.item.implicitHeight > 0) ? agentLoader.item.implicitHeight : 0
    readonly property real _mediaSecH: (mediaLoader.item && mediaLoader.item.implicitHeight > 0) ? mediaLoader.item.implicitHeight : 0
    readonly property real _idleSecH: idleWrap.implicitHeight
    readonly property real _dividerBlockH: 29.0  // 14px gap + 1px hairline + 14px gap

    readonly property real _targetStageH: {
        if (hasAgents && hasMedia) return _agentSecH + _dividerBlockH + _mediaSecH;
        if (hasAgents) return _agentSecH;
        if (hasMedia) return _mediaSecH;
        return _idleSecH;
    }
    readonly property real _agentTargetY: (agentFirst || !hasMedia) ? 0.0 : (_mediaSecH + _dividerBlockH)
    readonly property real _mediaTargetY: (!agentFirst || !hasAgents) ? 0.0 : (_agentSecH + _dividerBlockH)
    readonly property real _divTargetY: (agentFirst ? _agentSecH : _mediaSecH) + 14.0

    // Target expanded geometry
    readonly property real targetWidth: Math.min(Math.max(340, ShellConfig.islandExpandedWidth), Math.max(340, root.width - 28))
    readonly property real maxExpandedHeight: Math.max(240, Math.round(root.height * 0.70))
    readonly property real _targetHeaderH: hasActivity ? (headerRow.implicitHeight + 14) : 0
    readonly property real targetHeight: Math.min(maxExpandedHeight, Math.max(108, Math.round(_targetHeaderH + _targetStageH + 30)))

    // Live morph springs (maximize, live resize, minimize)
    property real _curWidth: IslandService.compactWidth
    property real _curHeight: IslandService.compactHeight
    property real _curRadius: 13.0
    property real _morphOpen: 0.0       // 0 = compact pill, 1 = expanded card
    property real _contentAlpha: 0.0    // Expanded interior reveal
    property real _contentScale: 0.93   // Subtle unfurl / tuck scale on interior
    property real _compactAlpha: 1.0    // Full-fidelity compact ghost crossfade
    property string _morphPhase: "closed"   // "closed" | "opening" | "open" | "closing"
    property bool _animRunning: false

    property var _wSpring: ({ x: 112, v: 0 })
    property var _hSpring: ({ x: 26, v: 0 })
    property real _elapsedSinceToggle: 0.0

    // Animated section transition states (smooth Music <-> Agent swaps & live enter/exit)
    property bool _stageInit: false
    property real _agentVis: 0.0
    property var _agentVisSp: ({ x: 0.0, v: 0.0 })
    property real _agentY: 0.0
    property var _agentYSp: ({ x: 0.0, v: 0.0 })

    property real _mediaVis: 0.0
    property var _mediaVisSp: ({ x: 0.0, v: 0.0 })
    property real _mediaY: 0.0
    property var _mediaYSp: ({ x: 0.0, v: 0.0 })

    property real _divVis: 0.0
    property var _divVisSp: ({ x: 0.0, v: 0.0 })
    property real _divY: 0.0
    property var _divYSp: ({ x: 0.0, v: 0.0 })

    property real _idleVis: 0.0
    property var _idleVisSp: ({ x: 0.0, v: 0.0 })

    property real _headerVis: 0.0
    property var _headerVisSp: ({ x: 0.0, v: 0.0 })

    // Depth cross-motion pulse when swapping Music <-> Agent priority
    property real _swapPulse: 0.0
    property var _swapPulseSp: ({ x: 0.0, v: 0.0 })

    // Live media position readout (refreshed every 250ms ONLY while expanded & playing)
    property real _mediaPosSec: 0.0
    property double _tickNowMs: Date.now()

    function _snapStageToTargets() {
        _agentVis = hasAgents ? 1.0 : 0.0;
        _agentVisSp = { x: _agentVis, v: 0.0 };
        _agentY = _agentTargetY;
        _agentYSp = { x: _agentY, v: 0.0 };

        _mediaVis = hasMedia ? 1.0 : 0.0;
        _mediaVisSp = { x: _mediaVis, v: 0.0 };
        _mediaY = _mediaTargetY;
        _mediaYSp = { x: _mediaY, v: 0.0 };

        _divVis = (hasAgents && hasMedia) ? 1.0 : 0.0;
        _divVisSp = { x: _divVis, v: 0.0 };
        _divY = _divTargetY;
        _divYSp = { x: _divY, v: 0.0 };

        _idleVis = (!hasAgents && !hasMedia) ? 1.0 : 0.0;
        _idleVisSp = { x: _idleVis, v: 0.0 };

        _headerVis = hasActivity ? 1.0 : 0.0;
        _headerVisSp = { x: _headerVis, v: 0.0 };

        _swapPulse = 0.0;
        _swapPulseSp = { x: 0.0, v: 0.0 };
    }

    function _wakeStage() {
        if (!_stageInit || _morphOpen < 0.06) {
            _snapStageToTargets();
        } else if (root.revealed || root.visible) {
            _animRunning = true;
        }
    }

    onHasAgentsChanged: {
        if (hasAgents && _stageInit && _morphOpen >= 0.06) {
            // Place entering agent section cleanly at its target slot before blooming in
            _agentY = _agentTargetY;
            _agentYSp = { x: _agentY, v: 0.0 };
        }
        _wakeStage();
    }
    onHasMediaChanged: {
        _refreshMediaCache();
        if (hasMedia && _stageInit && _morphOpen >= 0.06) {
            // Place entering media section cleanly at its target slot before blooming in
            _mediaY = _mediaTargetY;
            _mediaYSp = { x: _mediaY, v: 0.0 };
        }
        _wakeStage();
    }
    onAgentFirstChanged: {
        if (_stageInit && _morphOpen >= 0.06 && hasAgents && hasMedia) {
            _swapPulseSp = { x: 0.0, v: 6.2 };
        }
        _wakeStage();
    }
    on_AgentSecHChanged: _wakeStage()
    on_MediaSecHChanged: _wakeStage()
    on_IdleSecHChanged: _wakeStage()

    function _syncMediaPosition() {
        const p = SystemService.activePlayer;
        if (p && p.positionSupported) {
            const pos = Number(p.position);
            if (isFinite(pos) && pos >= 0) _mediaPosSec = pos;
        } else {
            _mediaPosSec = 0.0;
        }
    }

    function _formatMediaTime(sec) {
        if (!isFinite(sec) || sec < 0) return "0:00";
        const s = Math.floor(sec);
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const rem = s % 60;
        const rStr = rem < 10 ? ("0" + rem) : String(rem);
        if (h > 0) return h + ":" + (m < 10 ? ("0" + m) : String(m)) + ":" + rStr;
        return m + ":" + rStr;
    }

    function _formatElapsed(ms) {
        if (!ms || ms <= 0) return "0:00";
        const s = Math.max(0, Math.floor(ms / 1000));
        const m = Math.floor(s / 60);
        const rem = s % 60;
        return m + ":" + (rem < 10 ? ("0" + rem) : String(rem));
    }

    function _formatShortSec(ms) {
        if (!ms || ms < 1500) return "";
        const s = Math.floor(ms / 1000);
        if (s < 60) return s + "s";
        const m = Math.floor(s / 60);
        const rem = s % 60;
        return m + "m " + (rem < 10 ? ("0" + rem) : String(rem)) + "s";
    }

    // Track step-completion glint & newly completed step celebration
    property int _stepGlintSeq: 0
    property string _justCompletedStep: ""
    property var _prevDoneSet: ({})

    Connections {
        target: AntigravityService
        function onStepCompleted(convId, stepTitle, doneCount, totalCount) {
            root._stepGlintSeq += 1;
            root._justCompletedStep = stepTitle;
            justCompletedClearTimer.restart();
        }
    }

    Timer {
        id: justCompletedClearTimer
        interval: 900
        repeat: false
        onTriggered: root._justCompletedStep = ""
    }

    // Media position & agent turn elapsed timer (active ONLY while expanded)
    Timer {
        interval: 250
        repeat: true
        running: root.visible && root.revealed
        onTriggered: {
            root._tickNowMs = Date.now();
            if (root.hasMedia) root._syncMediaPosition();
        }
    }

    onRevealedChanged: {
        _elapsedSinceToggle = 0.0;
        if (revealed) {
            if (AntigravityService.primaryAgent) _cachedAgent = AntigravityService.primaryAgent;
            _refreshMediaCache();
            if (_morphOpen < 0.05) {
                const startW = Math.max(76, IslandService.compactWidth);
                _wSpring = { x: startW, v: 0.0 };
                _hSpring = { x: IslandService.compactHeight, v: 0.0 };
                _curWidth = startW;
                _curHeight = IslandService.compactHeight;
                _curRadius = 13.0;
                _compactAlpha = 1.0;
                _contentAlpha = 0.0;
                _contentScale = 0.92;
                _snapStageToTargets();
            }
            _morphPhase = "opening";
            _syncMediaPosition();
            _tickNowMs = Date.now();
        } else {
            _morphPhase = "closing";
        }
        _animRunning = true;
    }

    onTargetWidthChanged: {
        if (revealed) _animRunning = true;
    }
    onTargetHeightChanged: {
        if (revealed) _animRunning = true;
    }

    Component.onCompleted: {
        if (AntigravityService.primaryAgent) _cachedAgent = AntigravityService.primaryAgent;
        _refreshMediaCache();
        const startW = Math.max(76, IslandService.compactWidth);
        _wSpring = { x: startW, v: 0.0 };
        _hSpring = { x: IslandService.compactHeight, v: 0.0 };
        _curWidth = startW;
        _curHeight = IslandService.compactHeight;
        _curRadius = 13.0;
        _snapStageToTargets();
        _stageInit = true;
        // visible starts true on lazy-load creation (so onVisibleChanged won't fire); sync handoff explicitly
        IslandService.morphActive = visible;
        if (visible) {
            focusTrap.forceActiveFocus();
            _syncMediaPosition();
        }
        if (revealed) {
            _morphPhase = "opening";
            _animRunning = true;
        }
    }

    FrameAnimation {
        running: root._animRunning
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            root._elapsedSinceToggle += dt;
            const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;

            const cWStart = Math.max(76, IslandService.compactWidth);
            const cWEnd = Math.max(76, IslandService.compactTargetWidth);
            const cH = IslandService.compactHeight;
            const eW = root.targetWidth;
            const eH = root.targetHeight;

            let moving = false;

            if (root.revealed) {
                // Maximize bloom vs live expanded resize springs
                const isOpening = (root._morphPhase === "opening");
                const wOmega = 15.0;
                const wZeta = isOpening ? GlassPhysics._z(0.68, b) : GlassPhysics._z(0.82, b);
                const hOmega = isOpening ? 14.0 : 13.5;
                const hZeta = isOpening ? GlassPhysics._z(0.66, b) : GlassPhysics._z(0.80, b);

                const mh = GlassPhysics.stepSpring(root._hSpring, eH, hOmega, hZeta, dt);
                const mw = GlassPhysics.stepSpring(root._wSpring, eW, wOmega, wZeta, dt);
                if (mh || mw) moving = true;
                else if (isOpening) root._morphPhase = "open";

                root._curWidth = Math.max(cWStart * 0.85, root._wSpring.x);
                root._curHeight = Math.max(cH * 0.85, root._hSpring.x);

                const hProg = Math.max(0.0, Math.min(1.12, (root._curHeight - cH) / Math.max(1.0, eH - cH)));
                const wProg = (eW > cWStart + 12)
                    ? Math.max(0.0, Math.min(1.12, (root._curWidth - cWStart) / (eW - cWStart)))
                    : hProg;
                root._morphOpen = Math.max(0.0, Math.min(1.12, hProg * 0.65 + wProg * 0.35));
                root._curRadius = Math.min(root._curHeight * 0.5, 13.0 + (30.0 - 13.0) * Math.min(1.0, root._morphOpen));

                // Compact ghost smoothly dissolves out as the pill blooms open
                const ghostT = Math.max(0.0, 1.0 - Math.max(root._morphOpen / 0.40, root._elapsedSinceToggle / 0.14));
                root._compactAlpha += (ghostT - root._compactAlpha) * Math.min(1.0, dt * 24.0);
                if (Math.abs(ghostT - root._compactAlpha) > 0.004) moving = true;
                else root._compactAlpha = ghostT;

                // Expanded interior smoothly blooms & unfurls once shell opens past 26%
                const contentTarget = (root._morphOpen >= 0.26) ? 1.0 : 0.0;
                root._contentAlpha += (contentTarget - root._contentAlpha) * Math.min(1.0, dt * 12.5);
                if (Math.abs(contentTarget - root._contentAlpha) > 0.004) moving = true;
                else root._contentAlpha = contentTarget;

                const easeA = 1.0 - Math.pow(1.0 - root._contentAlpha, 3);
                root._contentScale = 0.92 + 0.08 * easeA;
            } else {
                // Minimize: tuck interior smoothly while shell glides back into the compact TopBar pill
                root._contentAlpha = Math.max(0.0, root._contentAlpha - dt / 0.135);
                if (root._contentAlpha > 0.001) moving = true;
                root._contentScale = 0.93 + 0.07 * root._contentAlpha;

                const hOmega = 17.0;
                const hZeta = GlassPhysics._z(0.86, b);
                const wOmega = 15.5;
                const wZeta = GlassPhysics._z(0.84, b);

                if (GlassPhysics.stepSpring(root._hSpring, cH, hOmega, hZeta, dt)) moving = true;
                if (GlassPhysics.stepSpring(root._wSpring, cWEnd, wOmega, wZeta, dt)) moving = true;

                root._curWidth = Math.max(70, root._wSpring.x);
                root._curHeight = Math.max(cH, root._hSpring.x);

                const hProg = Math.max(0.0, Math.min(1.0, (root._curHeight - cH) / Math.max(1.0, eH - cH)));
                const wProg = (eW > cWEnd + 12)
                    ? Math.max(0.0, Math.min(1.0, (root._curWidth - cWEnd) / (eW - cWEnd)))
                    : hProg;
                root._morphOpen = Math.max(0.0, Math.min(1.0, hProg * 0.65 + wProg * 0.35));
                root._curRadius = Math.min(root._curHeight * 0.5, 13.0 + (30.0 - 13.0) * root._morphOpen);

                // Compact ghost smoothly materializes back inside the shrinking pill before handoff
                const ghostT = Math.max(0.0, Math.min(1.0, (0.48 - root._morphOpen) / 0.38));
                root._compactAlpha += (ghostT - root._compactAlpha) * Math.min(1.0, dt * 24.0);
                if (Math.abs(ghostT - root._compactAlpha) > 0.004) moving = true;
                else root._compactAlpha = ghostT;
            }

            // Animate Music <-> Agent section visibility, vertical reorder & depth swap pulse
            const visInOmega = 15.0;
            const visInZeta = GlassPhysics._z(0.78, b);
            const visOutOmega = 18.0;
            const visOutZeta = 0.95;
            const posOmega = 14.5;
            const posZeta = GlassPhysics._z(0.76, b);

            const agVisT = root.hasAgents ? 1.0 : 0.0;
            if (GlassPhysics.stepSpring(root._agentVisSp, agVisT, agVisT > 0.5 ? visInOmega : visOutOmega, agVisT > 0.5 ? visInZeta : visOutZeta, dt)) moving = true;
            root._agentVis = Math.max(0.0, Math.min(1.08, root._agentVisSp.x));

            const mdVisT = root.hasMedia ? 1.0 : 0.0;
            if (GlassPhysics.stepSpring(root._mediaVisSp, mdVisT, mdVisT > 0.5 ? visInOmega : visOutOmega, mdVisT > 0.5 ? visInZeta : visOutZeta, dt)) moving = true;
            root._mediaVis = Math.max(0.0, Math.min(1.08, root._mediaVisSp.x));

            const dvVisT = (root.hasAgents && root.hasMedia) ? 1.0 : 0.0;
            if (GlassPhysics.stepSpring(root._divVisSp, dvVisT, dvVisT > 0.5 ? visInOmega : visOutOmega, dvVisT > 0.5 ? visInZeta : visOutZeta, dt)) moving = true;
            root._divVis = Math.max(0.0, Math.min(1.0, root._divVisSp.x));

            const idVisT = (!root.hasAgents && !root.hasMedia) ? 1.0 : 0.0;
            if (GlassPhysics.stepSpring(root._idleVisSp, idVisT, idVisT > 0.5 ? visInOmega : visOutOmega, idVisT > 0.5 ? visInZeta : visOutZeta, dt)) moving = true;
            root._idleVis = Math.max(0.0, Math.min(1.08, root._idleVisSp.x));

            const hdVisT = root.hasActivity ? 1.0 : 0.0;
            if (GlassPhysics.stepSpring(root._headerVisSp, hdVisT, hdVisT > 0.5 ? visInOmega : visOutOmega, hdVisT > 0.5 ? visInZeta : visOutZeta, dt)) moving = true;
            root._headerVis = Math.max(0.0, Math.min(1.0, root._headerVisSp.x));

            if (GlassPhysics.stepSpring(root._agentYSp, root._agentTargetY, posOmega, posZeta, dt)) moving = true;
            root._agentY = root._agentYSp.x;

            if (GlassPhysics.stepSpring(root._mediaYSp, root._mediaTargetY, posOmega, posZeta, dt)) moving = true;
            root._mediaY = root._mediaYSp.x;

            if (GlassPhysics.stepSpring(root._divYSp, root._divTargetY, posOmega, posZeta, dt)) moving = true;
            root._divY = root._divYSp.x;

            if (Math.abs(root._swapPulseSp.x) > 0.001 || Math.abs(root._swapPulseSp.v) > 0.005) {
                if (GlassPhysics.stepSpring(root._swapPulseSp, 0.0, 14.0, 0.82, dt)) moving = true;
                root._swapPulse = Math.max(0.0, Math.min(1.0, root._swapPulseSp.x));
            } else {
                root._swapPulse = 0.0;
            }

            if (!moving) {
                root._animRunning = false;
                if (!root.revealed) {
                    root._morphPhase = "closed";
                    root._morphOpen = 0.0;
                    root._curWidth = cWEnd;
                    root._curHeight = cH;
                    root._curRadius = 13.0;
                    root._compactAlpha = 1.0;
                } else {
                    root._morphPhase = "open";
                }
            }
        }
    }

    // Keyboard focus trap for Escape dismiss
    FocusScope {
        id: focusTrap
        anchors.fill: parent
        Keys.onEscapePressed: ShellState.closePopovers()
    }

    // Soft GPU SDF drop shadow (black 35%, blur 24, y +6) scaling cleanly with morph progress
    RectangularShadow {
        anchors.fill: islandShell
        offset: Qt.vector2d(0, 6)
        radius: islandShell.radius
        blur: 24
        spread: 0
        color: Qt.rgba(0, 0, 0, 0.35 * Math.min(1.0, root._morphOpen))
        visible: root._morphOpen > 0.02
    }

    // Main morphing Dynamic Island surface
    Rectangle {
        id: islandShell
        x: Math.round((root.width - width) * 0.5)
        y: IslandService.compactTopY
        width: Math.round(root._curWidth)
        height: Math.round(root._curHeight)
        radius: root._curRadius
        color: root.islandBg
        border.width: 1
        border.color: root.islandBorder
        clip: true

        // Absorb clicks inside the island so OverlayHost's fullCatcher doesn't dismiss on inner clicks
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.accepted = true
        }

        // Full-fidelity compact ghost mirroring DynamicIslandBar for a pixel-seamless handoff
        Item {
            id: compactGhost
            anchors.left: parent.left
            anchors.right: parent.right
            y: 0
            height: IslandService.compactHeight
            opacity: root._compactAlpha
            visible: opacity > 0.01

            readonly property string gMode: IslandService.compactMode
            readonly property bool gHasSides: gMode === "media" || gMode === "antigravity"
            readonly property real gPadH: gHasSides ? 7 : 13

            transform: [
                Scale {
                    xScale: 0.88 + 0.12 * root._compactAlpha
                    yScale: 0.88 + 0.12 * root._compactAlpha
                    origin.x: compactGhost.width * 0.5
                    origin.y: compactGhost.height * 0.5
                },
                Translate {
                    y: (1.0 - root._compactAlpha) * -3.0
                }
            ]

            // Left 20x20 ghost glyph (album art or Antigravity symbol)
            Item {
                anchors.left: parent.left
                anchors.leftMargin: compactGhost.gPadH
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                visible: compactGhost.gHasSides

                ClippingRectangle {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    radius: 10
                    color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.20)
                    visible: compactGhost.gMode === "media"

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "music_note"
                        size: 12
                        color: Theme.m3Primary
                        visible: root.effMediaArtUrl === "" || ghostArtImg.status !== Image.Ready
                    }

                    Image {
                        id: ghostArtImg
                        anchors.fill: parent
                        source: root.effMediaArtUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: false
                        mipmap: false
                        sourceSize.width: Math.max(20, Math.round(20 * Screen.devicePixelRatio))
                        sourceSize.height: Math.max(20, Math.round(20 * Screen.devicePixelRatio))
                        visible: root.effMediaArtUrl !== "" && status === Image.Ready
                    }
                }

                IslandOrb {
                    anchors.centerIn: parent
                    size: 20
                    visible: compactGhost.gMode === "antigravity"
                    active: visible && compactGhost.opacity > 0.05
                    stateName: AntigravityService.primaryOrbState
                    surfaceFg: root.islandFg
                }
            }

            // Center ghost clock (matches DynamicIslandBar date + time layout)
            Row {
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

                Text {
                    text: Qt.formatDateTime(SystemService.now, ShellConfig.effectiveTimeFormat)
                    font.family: ShellConfig.clockFontFamily !== "" ? ShellConfig.clockFontFamily : Theme.fontSans
                    font.pixelSize: Math.min(15, ShellConfig.clockFontSize)
                    font.weight: Font.DemiBold
                    font.letterSpacing: ShellConfig.clockLetterSpacing
                    font.features: ({ "tnum": 1 })
                    color: root.islandFg
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // Right 20x20 ghost glyph (faux visualizer or circular progress ring)
            Item {
                anchors.right: parent.right
                anchors.rightMargin: compactGhost.gPadH
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                visible: compactGhost.gHasSides

                IslandFauxVisualizer {
                    anchors.centerIn: parent
                    visible: compactGhost.gMode === "media"
                    active: visible && compactGhost.opacity > 0.05
                    playing: SystemService.mediaPlaying
                    barColor: Theme.m3Primary
                    pausedColor: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.34)
                    clickable: false
                }

                IslandCircularProgress {
                    anchors.centerIn: parent
                    visible: compactGhost.gMode === "antigravity"
                    active: visible && compactGhost.opacity > 0.05
                    size: 18
                    strokeWidth: 2.4
                    value: root.agentPercentFrac
                    indeterminate: root.agentTotalCount === 0
                    working: AntigravityService.primaryOrbState === "thinking" || AntigravityService.primaryOrbState === "tool"
                    trackColor: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.12)
                    fillColor: (AntigravityService.primaryOrbState === "needs_input")
                        ? Theme.m3Tertiary
                        : ((AntigravityService.primaryOrbState === "error") ? Theme.m3Error : Theme.m3Primary)
                }
            }
        }

        // Scrollable expanded content container (prevents overflow beyond 70% screen height)
        Flickable {
            id: islandFlick
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            anchors.topMargin: 14
            anchors.bottomMargin: 16
            contentWidth: width
            contentHeight: expandedColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height + 2
            opacity: root._contentAlpha
            visible: opacity > 0.01

            transform: [
                Scale {
                    xScale: root._contentScale
                    yScale: root._contentScale
                    origin.x: islandFlick.width * 0.5
                    origin.y: 0
                },
                Translate {
                    y: (1.0 - root._contentAlpha) * (root.revealed ? 8.0 : -6.0)
                }
            ]

            ColumnLayout {
                id: expandedColumn
                width: Math.max(200, root.targetWidth - 36)
                spacing: 0

                // =============================================================
                // TOP UTILITY HEADER: Clock · Date + Activity Switcher + Calendar
                // Shown only when media or Antigravity agents are active
                // =============================================================
                Item {
                    id: headerSlot
                    Layout.fillWidth: true
                    readonly property real _visClamped: Math.max(0.0, Math.min(1.0, root._headerVis))
                    implicitHeight: Math.round((headerRow.implicitHeight + 14) * _visClamped)
                    visible: _visClamped > 0.01
                    opacity: _visClamped * Math.min(1.0, root._contentAlpha * 1.15)
                    clip: _visClamped < 0.99

                    RowLayout {
                        id: headerRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        y: (1.0 - headerSlot._visClamped) * -8.0 + (1.0 - root._contentAlpha) * 4
                        spacing: 8

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: headerClockRow.implicitHeight

                            Row {
                                id: headerClockRow
                                spacing: 8
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    text: Qt.formatDateTime(SystemService.now, ShellConfig.effectiveTimeFormat)
                                    font.family: ShellConfig.clockFontFamily !== "" ? ShellConfig.clockFontFamily : Theme.fontSans
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    font.features: ({ "tnum": 1 })
                                    color: root.islandFg
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: Qt.formatDateTime(SystemService.now, "ddd, MMM d")
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: root.islandFgMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ShellState.closePopovers()
                            }
                        }

                        // Compact activity switcher pill (smoothly animates presence & Agents <-> Media roll)
                        Rectangle {
                            id: pinBtn
                            readonly property bool bothActive: root.hasMedia && root.hasAgents
                            readonly property bool isAgentsPref: ShellConfig.islandCompactActivity === "antigravity"
                            visible: opacity > 0.01
                            opacity: bothActive ? 1.0 : 0.0
                            implicitWidth: bothActive ? ((isAgentsPref ? pinAgentsRow.implicitWidth : pinMediaRow.implicitWidth) + 14) : 0
                            implicitHeight: 24
                            radius: 12
                            clip: true
                            color: pinMouse.containsMouse ? root.islandChipBg : root.islandCardBg

                            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on implicitWidth { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 150 } }

                            SpringDriver {
                                id: pinSpring
                                hovered: pinMouse.containsMouse
                                pressed: pinMouse.pressed
                                hoverScaleX: 1.05; hoverScaleY: 1.05
                                pressScaleX: 0.93; pressScaleY: 0.93
                            }
                            transform: Scale {
                                xScale: pinSpring.scaleX * (0.85 + 0.15 * pinBtn.opacity)
                                yScale: pinSpring.scaleY * (0.85 + 0.15 * pinBtn.opacity)
                                origin.x: pinBtn.width * 0.5; origin.y: pinBtn.height * 0.5
                            }

                            // Agents label slot (rolls vertically on toggle)
                            Row {
                                id: pinAgentsRow
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: pinBtn.isAgentsPref ? Math.round((pinBtn.height - height) * 0.5) : -14
                                opacity: pinBtn.isAgentsPref ? 1.0 : 0.0
                                spacing: 4

                                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                                Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

                                MaterialIcon {
                                    icon: "smart_toy"
                                    size: 13
                                    color: Theme.m3Primary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: "Agents"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: root.islandFgMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            // Media label slot (rolls vertically on toggle)
                            Row {
                                id: pinMediaRow
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: !pinBtn.isAgentsPref ? Math.round((pinBtn.height - height) * 0.5) : 24
                                opacity: !pinBtn.isAgentsPref ? 1.0 : 0.0
                                spacing: 4

                                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
                                Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

                                MaterialIcon {
                                    icon: "music_note"
                                    size: 13
                                    color: Theme.m3Primary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: "Media"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: root.islandFgMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: pinMouse
                                anchors.fill: parent
                                enabled: pinBtn.bothActive
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pinSpring.kick(0.95, -0.55);
                                    const next = (ShellConfig.islandCompactActivity === "antigravity") ? "media" : "antigravity";
                                    ShellConfig.setSetting("islandCompactActivity", next);
                                }
                            }
                        }

                        // Calendar button (replaces old clock-click calendar shortcut)
                        Rectangle {
                            id: calBtn
                            implicitWidth: 26
                            implicitHeight: 26
                            radius: 13
                            color: calBtnMouse.containsMouse ? root.islandChipBg : root.islandCardBg

                            SpringDriver {
                                id: calBtnSpring
                                hovered: calBtnMouse.containsMouse
                                pressed: calBtnMouse.pressed
                                hoverScaleX: 1.07; hoverScaleY: 1.07
                                pressScaleX: 0.91; pressScaleY: 0.91
                            }
                            transform: Scale {
                                xScale: calBtnSpring.scaleX; yScale: calBtnSpring.scaleY
                                origin.x: calBtn.width * 0.5; origin.y: calBtn.height * 0.5
                            }

                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: "calendar_month"
                                size: 15
                                color: root.islandFg
                            }

                            MouseArea {
                                id: calBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ShellState.activePopover = "calendar"
                            }
                        }
                    }
                }

                // =============================================================
                // ANIMATED SECTIONS STAGE (smooth Music <-> Agent reorder & enter/exit)
                // =============================================================
                Item {
                    id: sectionsStage
                    Layout.fillWidth: true
                    implicitHeight: Math.max(
                        root._targetStageH,
                        Math.max(
                            root._agentVis > 0.01 ? (root._agentY + root._agentSecH) : 0,
                            root._mediaVis > 0.01 ? (root._mediaY + root._mediaSecH) : 0,
                            root._idleVis > 0.01 ? root._idleSecH : 0
                        )
                    )

                    // Persistent Antigravity Agent Section (glides smoothly on priority swap & fades cleanly on enter/exit)
                    Item {
                        id: agentWrap
                        width: parent.width
                        height: root._agentSecH
                        y: root._agentY
                        z: root.agentFirst ? 2 : 1
                        visible: root._agentVis > 0.01
                        readonly property real _staggerAlpha: root.agentFirst
                            ? Math.max(0.0, Math.min(1.0, (root._contentAlpha - 0.06) / 0.94))
                            : Math.max(0.0, Math.min(1.0, (root._contentAlpha - 0.14) / 0.86))
                        readonly property real _visClamped: Math.max(0.0, Math.min(1.0, root._agentVis))
                        readonly property real _swapDepthScale: root.agentFirst
                            ? (1.0 + 0.018 * root._swapPulse)
                            : (1.0 - 0.028 * root._swapPulse)
                        opacity: _visClamped * _staggerAlpha

                        transform: [
                            Scale {
                                xScale: (0.94 + 0.06 * agentWrap._visClamped) * agentWrap._swapDepthScale
                                yScale: (0.94 + 0.06 * agentWrap._visClamped) * agentWrap._swapDepthScale
                                origin.x: agentWrap.width * 0.5
                                origin.y: agentWrap.height * 0.5
                            },
                            Translate {
                                y: (1.0 - agentWrap._staggerAlpha) * 8.0 + (1.0 - agentWrap._visClamped) * -8.0
                            }
                        ]

                        Loader {
                            id: agentLoader
                            width: parent.width
                            active: root.hasAgents || root._agentVis > 0.01
                            sourceComponent: agentSectionComp
                        }
                    }

                    // Smoothly gliding 1px hairline divider between both activities
                    Rectangle {
                        id: sectionDivider
                        width: parent.width
                        height: 1
                        y: root._divY
                        z: 0
                        visible: root._divVis > 0.01
                        opacity: root._divVis * Math.max(0.0, Math.min(1.0, (root._contentAlpha - 0.10) / 0.90))
                        color: root.islandHairline
                    }

                    // Persistent Media Section (glides smoothly on priority swap & fades cleanly on enter/exit)
                    Item {
                        id: mediaWrap
                        width: parent.width
                        height: root._mediaSecH
                        y: root._mediaY
                        z: root.agentFirst ? 1 : 2
                        visible: root._mediaVis > 0.01
                        readonly property real _staggerAlpha: !root.agentFirst
                            ? Math.max(0.0, Math.min(1.0, (root._contentAlpha - 0.06) / 0.94))
                            : Math.max(0.0, Math.min(1.0, (root._contentAlpha - 0.14) / 0.86))
                        readonly property real _visClamped: Math.max(0.0, Math.min(1.0, root._mediaVis))
                        readonly property real _swapDepthScale: !root.agentFirst
                            ? (1.0 + 0.018 * root._swapPulse)
                            : (1.0 - 0.028 * root._swapPulse)
                        opacity: _visClamped * _staggerAlpha

                        transform: [
                            Scale {
                                xScale: (0.94 + 0.06 * mediaWrap._visClamped) * mediaWrap._swapDepthScale
                                yScale: (0.94 + 0.06 * mediaWrap._visClamped) * mediaWrap._swapDepthScale
                                origin.x: mediaWrap.width * 0.5
                                origin.y: mediaWrap.height * 0.5
                            },
                            Translate {
                                y: (1.0 - mediaWrap._staggerAlpha) * 8.0 + (1.0 - mediaWrap._visClamped) * -8.0
                            }
                        ]

                        Loader {
                            id: mediaLoader
                            width: parent.width
                            active: root.hasMedia || root._mediaVis > 0.01
                            sourceComponent: mediaSectionComp
                        }
                    }

                    // Smoothly crossfading Idle / Empty state (greeting + large clock with seconds + day & date)
                    ColumnLayout {
                        id: idleWrap
                        width: parent.width
                        y: 0
                        spacing: 2
                        visible: root._idleVis > 0.01
                        readonly property real _visClamped: Math.max(0.0, Math.min(1.0, root._idleVis))
                        opacity: _visClamped * Math.max(0.0, Math.min(1.0, (root._contentAlpha - 0.06) / 0.94))

                        transform: [
                            Scale {
                                xScale: 0.95 + 0.05 * idleWrap._visClamped
                                yScale: 0.95 + 0.05 * idleWrap._visClamped
                                origin.x: idleWrap.width * 0.5
                                origin.y: idleWrap.height * 0.5
                            },
                            Translate {
                                y: (1.0 - idleWrap._visClamped) * 6.0
                            }
                        ]

                        // Centered small greeting
                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: 8
                            horizontalAlignment: Text.AlignHCenter
                            text: SystemService.greeting()
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            font.letterSpacing: 0.2
                            color: root.islandFgMuted
                        }

                        // Large clock with seconds
                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            Layout.bottomMargin: 2
                            horizontalAlignment: Text.AlignHCenter
                            text: Qt.formatDateTime(SystemService.now, ShellConfig.clockUse12Hour ? "h:mm:ss AP" : "HH:mm:ss")
                            font.family: ShellConfig.clockFontFamily !== "" ? ShellConfig.clockFontFamily : Theme.fontSans
                            font.pixelSize: 44
                            font.weight: Font.Bold
                            font.variableAxes: ({ "opsz": 32 })
                            font.letterSpacing: ShellConfig.clockLetterSpacing !== 0 ? ShellConfig.clockLetterSpacing : -0.8
                            font.features: ({ "tnum": 1 })
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 28
                            color: root.islandFg
                        }

                        // Fine print day & date (click opens Calendar)
                        Text {
                            id: idleDateText
                            Layout.alignment: Qt.AlignHCenter
                            Layout.bottomMargin: 6
                            horizontalAlignment: Text.AlignHCenter
                            text: Qt.formatDateTime(SystemService.now, "dddd, MMMM d")
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            font.letterSpacing: 0.2
                            color: idleDateMouse.containsMouse
                                ? root.islandFg
                                : Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.50)

                            Behavior on color { ColorAnimation { duration: 150 } }

                            MouseArea {
                                id: idleDateMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ShellState.activePopover = "calendar"
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // MEDIA SECTION COMPONENT (~132px)
    // =========================================================================
    Component {
        id: mediaSectionComp

        ColumnLayout {
            id: mediaSec
            width: parent ? parent.width : 384
            spacing: 10

            readonly property real trackLen: SystemService.mediaLength
            readonly property real trackProg: (trackLen > 0)
                ? Math.max(0.0, Math.min(1.0, root._mediaPosSec / trackLen))
                : 0.0
            readonly property string artistAlbumText: {
                const a = root.effMediaArtist || "";
                const alb = root.effMediaAlbum || "";
                if (a && alb && alb.toLowerCase() !== a.toLowerCase()) return a + " — " + alb;
                return a || alb || "Unknown Artist";
            }

            // Row 1: Album Art + Track Metadata + App Badge
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                // 52x52 Album Art (radius 12, scale pop on track change)
                Item {
                    id: expArtBox
                    Layout.preferredWidth: 52
                    Layout.preferredHeight: 52

                    property real _popScale: 1.0
                    Connections {
                        target: SystemService
                        function onMediaArtUrlChanged() {
                            artPopAnim.restart();
                        }
                    }
                    SequentialAnimation {
                        id: artPopAnim
                        NumberAnimation { target: expArtBox; property: "_popScale"; from: 0.86; to: 1.04; duration: 170; easing.type: Easing.OutCubic }
                        NumberAnimation { target: expArtBox; property: "_popScale"; from: 1.04; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
                    }
                    transform: Scale {
                        xScale: expArtBox._popScale; yScale: expArtBox._popScale
                        origin.x: 26; origin.y: 26
                    }

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: 12
                        color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.18)

                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "album"
                            size: 26
                            color: Theme.m3Primary
                            visible: root.effMediaArtUrl === "" || expArtImg.status !== Image.Ready
                        }

                        Image {
                            id: expArtImg
                            anchors.fill: parent
                            source: root.effMediaArtUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: false
                            mipmap: false
                            sourceSize.width: Math.max(52, Math.round(52 * Screen.devicePixelRatio))
                            sourceSize.height: Math.max(52, Math.round(52 * Screen.devicePixelRatio))
                            visible: root.effMediaArtUrl !== "" && status === Image.Ready
                        }
                    }
                }

                // Title & Artist — Album
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 3

                    MarqueeText {
                        Layout.fillWidth: true
                        height: 20
                        text: root.effMediaTitle
                        fontFamily: Theme.fontSans
                        fontPixelSize: 14
                        fontWeight: Font.DemiBold
                        color: root.islandFg
                        active: root.visible && root.revealed
                    }

                    MarqueeText {
                        Layout.fillWidth: true
                        height: 17
                        text: mediaSec.artistAlbumText
                        fontFamily: Theme.fontSans
                        fontPixelSize: 12
                        fontWeight: Font.Normal
                        color: root.islandFgMuted
                        active: root.visible && root.revealed
                    }
                }

                // Player app badge (clicks to raise app)
                Rectangle {
                    visible: root.effMediaIdentity !== ""
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: appBadgeRow.implicitWidth + 12
                    implicitHeight: 22
                    radius: 11
                    color: appBadgeMouse.containsMouse ? root.islandChipBg : root.islandCardBg

                    Row {
                        id: appBadgeRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            icon: "open_in_new"
                            size: 11
                            color: root.islandFgMuted
                            visible: SystemService.mediaCanRaise
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.effMediaIdentity
                            font.family: Theme.fontSans
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: root.islandFgMuted
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: appBadgeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: SystemService.mediaCanRaise ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (SystemService.activePlayer && SystemService.mediaCanRaise) {
                                SystemService.activePlayer.raise();
                                ShellState.closePopovers();
                            }
                        }
                    }
                }
            }

            // Row 2: Real 48-bar CAVA Visualizer + Interactive Progress Bar
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                IslandAudioProgress {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    progress: mediaSec.trackProg
                    playing: SystemService.mediaPlaying
                    active: root.visible
                    canSeek: SystemService.mediaCanSeek
                    spectrum: IslandService.expandedSpectrum
                    spectrumActive: IslandService.expandedSpectrumActive
                    activeColor: Theme.m3Primary
                    inactiveColor: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.25)
                    onSeekRequested: frac => {
                        const p = SystemService.activePlayer;
                        if (p && SystemService.mediaCanSeek && mediaSec.trackLen > 0) {
                            const targetSec = Math.max(0, Math.min(mediaSec.trackLen, frac * mediaSec.trackLen));
                            p.position = targetSec;
                            root._mediaPosSec = targetSec;
                        }
                    }
                }

                // Timestamps (elapsed / remaining)
                RowLayout {
                    Layout.fillWidth: true
                    visible: mediaSec.trackLen > 0

                    Text {
                        text: root._formatMediaTime(root._mediaPosSec)
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: root.islandFgMuted
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: "-" + root._formatMediaTime(Math.max(0, mediaSec.trackLen - root._mediaPosSec))
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: root.islandFgMuted
                    }
                }
            }

            // Row 3: Playback Controls (Prev · Inverse Play/Pause · Next)
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 24

                // Previous button (nudges -4px on press)
                Item {
                    id: prevBtn
                    width: 36; height: 36
                    anchors.verticalCenter: parent.verticalCenter
                    property real nudgeX: 0

                    SpringDriver {
                        id: prevSpring
                        hovered: prevMouse.containsMouse
                        pressed: prevMouse.pressed
                        hoverScaleX: 1.09; hoverScaleY: 1.09
                        pressScaleX: 0.88; pressScaleY: 0.88
                    }

                    SequentialAnimation {
                        id: prevNudgeAnim
                        NumberAnimation { target: prevBtn; property: "nudgeX"; to: -4; duration: 90; easing.type: Easing.OutCubic }
                        NumberAnimation { target: prevBtn; property: "nudgeX"; to: 0; duration: 220; easing.type: Easing.OutBack }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 18
                        color: prevMouse.containsMouse ? root.islandCardBg : "transparent"
                        x: prevBtn.nudgeX
                        transform: Scale {
                            xScale: prevSpring.scaleX; yScale: prevSpring.scaleY
                            origin.x: 18; origin.y: 18
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "skip_previous"
                            size: 24
                            filled: true
                            color: root.islandFg
                        }
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            prevNudgeAnim.restart();
                            if (SystemService.activePlayer) SystemService.activePlayer.previous();
                        }
                    }
                }

                // Play / Pause: 40px inverse circle with +-90 deg rotate + scale cross-morph
                Item {
                    width: 40; height: 40
                    anchors.verticalCenter: parent.verticalCenter

                    SpringDriver {
                        id: playSpring
                        hovered: playMouse.containsMouse
                        pressed: playMouse.pressed
                        hoverScaleX: 1.08; hoverScaleY: 1.08
                        pressScaleX: 0.88; pressScaleY: 0.88
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 20
                        color: root.islandFg
                        transform: Scale {
                            xScale: playSpring.scaleX; yScale: playSpring.scaleY
                            origin.x: 20; origin.y: 20
                        }

                        // Play glyph
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "play_arrow"
                            size: 24
                            filled: true
                            color: root.islandBg
                            opacity: SystemService.mediaPlaying ? 0.0 : 1.0
                            scale: SystemService.mediaPlaying ? 0.45 : 1.0
                            rotation: SystemService.mediaPlaying ? 90 : 0
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutCubic } }
                            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                            Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        }

                        // Pause glyph
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "pause"
                            size: 24
                            filled: true
                            color: root.islandBg
                            opacity: SystemService.mediaPlaying ? 1.0 : 0.0
                            scale: SystemService.mediaPlaying ? 1.0 : 0.45
                            rotation: SystemService.mediaPlaying ? 0 : -90
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutCubic } }
                            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                            Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        }
                    }

                    MouseArea {
                        id: playMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (SystemService.activePlayer) SystemService.activePlayer.togglePlaying();
                        }
                    }
                }

                // Next button (nudges +4px on press)
                Item {
                    id: nextBtn
                    width: 36; height: 36
                    anchors.verticalCenter: parent.verticalCenter
                    property real nudgeX: 0

                    SpringDriver {
                        id: nextSpring
                        hovered: nextMouse.containsMouse
                        pressed: nextMouse.pressed
                        hoverScaleX: 1.09; hoverScaleY: 1.09
                        pressScaleX: 0.88; pressScaleY: 0.88
                    }

                    SequentialAnimation {
                        id: nextNudgeAnim
                        NumberAnimation { target: nextBtn; property: "nudgeX"; to: 4; duration: 90; easing.type: Easing.OutCubic }
                        NumberAnimation { target: nextBtn; property: "nudgeX"; to: 0; duration: 220; easing.type: Easing.OutBack }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 18
                        color: nextMouse.containsMouse ? root.islandCardBg : "transparent"
                        x: nextBtn.nudgeX
                        transform: Scale {
                            xScale: nextSpring.scaleX; yScale: nextSpring.scaleY
                            origin.x: 18; origin.y: 18
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "skip_next"
                            size: 24
                            filled: true
                            color: root.islandFg
                        }
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            nextNudgeAnim.restart();
                            if (SystemService.activePlayer) SystemService.activePlayer.next();
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // ANTIGRAVITY "MISSION CONTROL" SECTION COMPONENT
    // =========================================================================
    Component {
        id: agentSectionComp

        ColumnLayout {
            id: agSec
            width: parent ? parent.width : 384
            spacing: 10

            readonly property var conv: root.primaryAgent
            readonly property var nowInfo: root.agentNow
            readonly property string wsName: AntigravityService.workspaceLabel(conv)
            readonly property string modelNice: conv ? AntigravityService.prettyModelName(conv.modelName) : ""
            readonly property real turnElapsedMs: (conv && conv.turnStartedAtMs > 0)
                ? Math.max(0, root._tickNowMs - conv.turnStartedAtMs)
                : 0
            readonly property real toolElapsedMs: (nowInfo && nowInfo.startedAtMs > 0)
                ? Math.max(0, root._tickNowMs - nowInfo.startedAtMs)
                : 0
            readonly property var tokensObj: (conv && conv.sessionTokenTotals) ? conv.sessionTokenTotals : null
            readonly property int totalTokens: tokensObj ? (tokensObj.totalTokens || 0) : 0
            readonly property int totalToolCalls: (conv && conv.counters) ? (conv.counters.toolCalls || 0) : 0

            // Header: Orb + Workspace · Model + Progress Bar + Rolling Counter + Turn Timer
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                IslandOrb {
                    size: 22
                    active: root.visible
                    stateName: AntigravityService.primaryOrbState
                    surfaceFg: root.islandFg
                    Layout.alignment: Qt.AlignVCenter
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: agSec.wsName
                            font.family: Theme.fontSans
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: root.islandFg
                            elide: Text.ElideRight
                            Layout.maximumWidth: 160
                        }

                        Text {
                            visible: agSec.modelNice !== ""
                            text: "·  " + agSec.modelNice
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: root.islandFgMuted
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Row {
                        spacing: 4
                        visible: agSec.turnElapsedMs > 0
                        MaterialIcon {
                            icon: "timer"
                            size: 11
                            color: root.islandFgDim
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root._formatElapsed(agSec.turnElapsedMs)
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            color: root.islandFgDim
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                // Right: M3 progress bar + vertically-rolling done/total counter
                Row {
                    spacing: 8
                    Layout.alignment: Qt.AlignVCenter

                    IslandProgressBar {
                        anchors.verticalCenter: parent.verticalCenter
                        barWidth: 54
                        barHeight: 5
                        value: root.agentPercentFrac
                        indeterminate: root.agentTotalCount === 0 && !AntigravityService.isCelebrating
                        active: root.visible
                        glintSeq: root._stepGlintSeq
                        trackColor: root.islandHairline
                        fillColor: (AntigravityService.primaryOrbState === "needs_input")
                            ? Theme.m3Tertiary
                            : ((AntigravityService.primaryOrbState === "error") ? Theme.m3Error : Theme.m3Primary)
                    }

                    // Rolling counter readout
                    Item {
                        id: rollingCounter
                        visible: root.agentTotalCount > 0
                        width: countMetrics.advanceWidth + 4
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter
                        clip: true

                        property string _curText: root.agentDoneCount + "/" + root.agentTotalCount
                        property string _prevText: _curText
                        property real _rollProg: 1.0

                        readonly property string _liveText: root.agentDoneCount + "/" + root.agentTotalCount
                        on_LiveTextChanged: {
                            if (_liveText !== _curText) {
                                _prevText = _curText;
                                _curText = _liveText;
                                rollAnim.restart();
                            }
                        }

                        NumberAnimation {
                            id: rollAnim
                            target: rollingCounter
                            property: "_rollProg"
                            from: 0.0; to: 1.0
                            duration: 280
                            easing.type: Easing.OutBack
                        }

                        TextMetrics {
                            id: countMetrics
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            text: root.agentTotalCount + "/" + root.agentTotalCount
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: rollingCounter._rollProg * 16
                            opacity: 1.0 - rollingCounter._rollProg
                            text: rollingCounter._prevText
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            color: root.islandFg
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: (rollingCounter._rollProg - 1.0) * 16
                            opacity: rollingCounter._rollProg
                            text: rollingCounter._curText
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            color: root.islandFg
                        }
                    }
                }
            }

            // =================================================================
            // "NOW" LIVE ACTIVITY CARD (smooth vertical scroll on state change)
            // =================================================================
            Rectangle {
                id: nowCard
                Layout.fillWidth: true
                implicitHeight: nowCardCol.implicitHeight + 20
                radius: 14
                clip: true

                readonly property color tintBg: {
                    const t = agSec.nowInfo ? agSec.nowInfo.tint : "normal";
                    if (t === "tertiary") return Qt.rgba(Theme.m3Tertiary.r, Theme.m3Tertiary.g, Theme.m3Tertiary.b, Theme.isLight ? 0.14 : 0.16);
                    if (t === "error") return Qt.rgba(Theme.m3Error.r, Theme.m3Error.g, Theme.m3Error.b, Theme.isLight ? 0.14 : 0.16);
                    if (t === "primary") return Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, Theme.isLight ? 0.14 : 0.16);
                    return root.islandCardBg;
                }
                readonly property color accentCol: {
                    const t = agSec.nowInfo ? agSec.nowInfo.tint : "normal";
                    if (t === "tertiary") return Theme.m3Tertiary;
                    if (t === "error") return Theme.m3Error;
                    return Theme.m3Primary;
                }

                color: tintBg
                border.width: (agSec.nowInfo && agSec.nowInfo.tint !== "normal") ? 1 : 0
                border.color: Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.35)

                Behavior on color { ColorAnimation { duration: 280; easing.type: Easing.InOutCubic } }
                Behavior on implicitHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                // Subtle vertical enter pop whenever the live activity headline changes
                property string _activitySig: (agSec.nowInfo ? (agSec.nowInfo.kind + "|" + agSec.nowInfo.primary) : "")
                property real _swapY: 0.0
                property real _swapOp: 1.0
                on_ActivitySigChanged: nowSwapAnim.restart()

                ParallelAnimation {
                    id: nowSwapAnim
                    NumberAnimation { target: nowCard; property: "_swapY"; from: -10; to: 0; duration: 240; easing.type: Easing.OutBack }
                    NumberAnimation { target: nowCard; property: "_swapOp"; from: 0.25; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
                }

                ColumnLayout {
                    id: nowCardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 6
                    opacity: nowCard._swapOp
                    transform: Translate { y: nowCard._swapY }

                    // Main activity header line
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        MaterialIcon {
                            icon: agSec.nowInfo ? agSec.nowInfo.icon : "neurology"
                            size: 16
                            color: nowCard.accentCol
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 1
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            // Primary line (with subtle animated shimmer while thinking)
                            Item {
                                Layout.fillWidth: true
                                implicitHeight: primaryNowText.implicitHeight

                                Text {
                                    id: primaryNowText
                                    width: parent.width
                                    text: agSec.nowInfo ? agSec.nowInfo.primary : "Thinking…"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: root.islandFg
                                    elide: Text.ElideRight
                                    maximumLineCount: (agSec.nowInfo && agSec.nowInfo.kind === "question") ? 3 : 1
                                    wrapMode: (agSec.nowInfo && agSec.nowInfo.kind === "question") ? Text.Wrap : Text.NoWrap

                                    // Gentle breathing opacity shimmer when thinking
                                    SequentialAnimation on opacity {
                                        running: root.visible && agSec.nowInfo && agSec.nowInfo.isThinking
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 1.0; to: 0.58; duration: 950; easing.type: Easing.InOutSine }
                                        NumberAnimation { from: 0.58; to: 1.0; duration: 950; easing.type: Easing.InOutSine }
                                        onRunningChanged: if (!running) primaryNowText.opacity = 1.0
                                    }
                                }
                            }

                            // Secondary line (command, file path, thinking preview, review summary)
                            Text {
                                visible: agSec.nowInfo && agSec.nowInfo.secondary !== ""
                                Layout.fillWidth: true
                                text: agSec.nowInfo ? agSec.nowInfo.secondary : ""
                                font.family: (agSec.nowInfo && agSec.nowInfo.monoSecondary) ? Theme.fontMono : Theme.fontSans
                                font.pixelSize: (agSec.nowInfo && agSec.nowInfo.monoSecondary) ? 11 : 12
                                color: root.islandFgMuted
                                elide: Text.ElideRight
                                maximumLineCount: (agSec.nowInfo && agSec.nowInfo.monoSecondary) ? 1 : 2
                                wrapMode: (agSec.nowInfo && agSec.nowInfo.monoSecondary) ? Text.NoWrap : Text.Wrap
                            }
                        }

                        // Elapsed timer for tools running > 1.5s
                        Text {
                            visible: agSec.toolElapsedMs >= 1500
                                && agSec.nowInfo
                                && (agSec.nowInfo.kind === "tool" || agSec.nowInfo.kind === "parallel")
                            text: root._formatShortSec(agSec.toolElapsedMs)
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            color: nowCard.accentCol
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 1
                        }
                    }

                    // Parallel tool chips (max 3 + "+n")
                    ColumnLayout {
                        visible: agSec.nowInfo && agSec.nowInfo.kind === "parallel" && agSec.nowInfo.parallelTools.length > 0
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: (agSec.nowInfo && agSec.nowInfo.parallelTools)
                                ? agSec.nowInfo.parallelTools.slice(0, 3)
                                : []

                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: 8
                                color: root.islandCardBg

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    MaterialIcon {
                                        icon: modelData.icon || "build"
                                        size: 13
                                        color: Theme.m3Primary
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.label || ""
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: root.islandFg
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        readonly property real tMs: modelData.startedAtMs > 0
                                            ? Math.max(0, root._tickNowMs - modelData.startedAtMs)
                                            : 0
                                        visible: tMs >= 1500
                                        text: root._formatShortSec(tMs)
                                        font.family: Theme.fontSans
                                        font.pixelSize: 10
                                        font.features: ({ "tnum": 1 })
                                        color: root.islandFgMuted
                                    }
                                }
                            }
                        }

                        Text {
                            visible: agSec.nowInfo && agSec.nowInfo.parallelTools.length > 3
                            text: "+" + (agSec.nowInfo ? (agSec.nowInfo.parallelTools.length - 3) : 0) + " more running"
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: root.islandFgMuted
                            Layout.leftMargin: 4
                        }
                    }

                    // Question option chips + Focus Antigravity CTA
                    Flow {
                        visible: agSec.nowInfo && agSec.nowInfo.kind === "question" && agSec.nowInfo.questionOptions.length > 0
                        Layout.fillWidth: true
                        spacing: 5

                        Repeater {
                            model: (agSec.nowInfo && agSec.nowInfo.questionOptions)
                                ? agSec.nowInfo.questionOptions.slice(0, 4)
                                : []

                            Rectangle {
                                required property var modelData
                                width: Math.min(nowCard.width - 28, optText.implicitWidth + 14)
                                height: 22
                                radius: 11
                                color: root.islandChipBg

                                Text {
                                    id: optText
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, parent.width - 12)
                                    text: String(modelData || "")
                                    font.family: Theme.fontSans
                                    font.pixelSize: 11
                                    color: root.islandFgMuted
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    // Focus CTA for question / plan review
                    Rectangle {
                        id: ctaBtn
                        visible: agSec.nowInfo && (agSec.nowInfo.kind === "question" || agSec.nowInfo.kind === "review")
                        Layout.alignment: Qt.AlignRight
                        implicitWidth: ctaRow.implicitWidth + 18
                        implicitHeight: 26
                        radius: 13
                        color: Theme.m3Tertiary

                        SpringDriver {
                            id: ctaSpring
                            hovered: ctaMouse.containsMouse
                            pressed: ctaMouse.pressed
                            hoverScaleX: 1.04; hoverScaleY: 1.04
                            pressScaleX: 0.94; pressScaleY: 0.94
                        }
                        transform: Scale {
                            xScale: ctaSpring.scaleX; yScale: ctaSpring.scaleY
                            origin.x: ctaBtn.width * 0.5; origin.y: ctaBtn.height * 0.5
                        }

                        Row {
                            id: ctaRow
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: (agSec.nowInfo && agSec.nowInfo.kind === "review")
                                    ? "Review in Antigravity"
                                    : "Answer in Antigravity"
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Theme.m3OnTertiary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            MaterialIcon {
                                icon: "north_east"
                                size: 13
                                color: Theme.m3OnTertiary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: ctaMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AntigravityService.focusAntigravityWindow()
                        }
                    }
                }
            }

            // =================================================================
            // TIMELINE CHECKLIST (auto-scrolls to keep active step centered)
            // =================================================================
            ListView {
                id: stepsList
                visible: root.agentSteps.length > 0
                Layout.fillWidth: true
                readonly property int rowH: 28
                Layout.preferredHeight: Math.min(root.agentSteps.length, 6) * rowH
                clip: true
                spacing: 0
                boundsBehavior: Flickable.StopAtBounds
                interactive: root.agentSteps.length > 6
                model: root.agentSteps

                function _centerActiveStep() {
                    const list = root.agentSteps;
                    if (!list || list.length <= 6) return;
                    for (let i = 0; i < list.length; i++) {
                        if (list[i] && list[i].status === "in_progress") {
                            positionViewAtIndex(i, ListView.Center);
                            return;
                        }
                    }
                }

                onCountChanged: Qt.callLater(_centerActiveStep)
                Connections {
                    target: root
                    function onAgentStepsChanged() { Qt.callLater(stepsList._centerActiveStep); }
                }

                delegate: Item {
                    id: stepRow
                    required property var modelData
                    required property int index

                    width: stepsList.width
                    height: stepsList.rowH

                    readonly property string st: (modelData && modelData.status) ? modelData.status : "pending"
                    readonly property string title: (modelData && modelData.title) ? modelData.title : ""
                    readonly property bool isDone: st === "done"
                    readonly property bool isActive: st === "in_progress"
                    readonly property bool isFailed: st === "failed"
                    readonly property bool isSkipped: st === "skipped"
                    readonly property bool hasNext: index < (stepsList.count - 1)
                    readonly property bool justPopped: isDone && root._justCompletedStep === title

                    // Left timeline node & connector
                    Item {
                        id: nodeCol
                        width: 22
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left

                        // Vertical connector down to next node
                        Rectangle {
                            visible: stepRow.hasNext
                            x: Math.round((nodeCol.width - width) * 0.5)
                            y: 20
                            width: 2
                            height: stepRow.height - 16
                            radius: 1
                            color: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.14)

                            // Primary fill overlay grows smoothly downward when step completes
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                radius: 1
                                height: stepRow.isDone ? parent.height : 0
                                color: Theme.m3Primary
                                Behavior on height { NumberAnimation { duration: 280; easing.type: Easing.OutBack } }
                            }
                        }

                        // Status Node (15x15)
                        Item {
                            id: nodeDot
                            width: 15
                            height: 15
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 6

                            property real _popS: 1.0
                            Connections {
                                target: stepRow
                                function onJustPoppedChanged() {
                                    if (stepRow.justPopped) nodePopAnim.restart();
                                }
                            }
                            SequentialAnimation {
                                id: nodePopAnim
                                NumberAnimation { target: nodeDot; property: "_popS"; from: 0.72; to: 1.24; duration: 160; easing.type: Easing.OutCubic }
                                NumberAnimation { target: nodeDot; property: "_popS"; from: 1.24; to: 1.0; duration: 180; easing.type: Easing.OutBack }
                            }
                            transform: Scale {
                                xScale: nodeDot._popS; yScale: nodeDot._popS
                                origin.x: 7.5; origin.y: 7.5
                            }

                            // Done: filled M3 primary circle + checkmark
                            Rectangle {
                                visible: stepRow.isDone
                                anchors.fill: parent
                                radius: 7.5
                                color: Theme.m3Primary

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: "check"
                                    size: 11
                                    filled: true
                                    color: Theme.m3OnPrimary
                                }
                            }

                            // In-progress: spinning primary arc
                            Item {
                                visible: stepRow.isActive
                                anchors.fill: parent

                                Shape {
                                    id: spinArc
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.25)
                                        strokeWidth: 2
                                        PathAngleArc {
                                            centerX: 7.5; centerY: 7.5; radiusX: 5.5; radiusY: 5.5
                                            startAngle: 0; sweepAngle: 360
                                        }
                                    }

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: Theme.m3Primary
                                        strokeWidth: 2
                                        capStyle: ShapePath.RoundCap
                                        PathAngleArc {
                                            centerX: 7.5; centerY: 7.5; radiusX: 5.5; radiusY: 5.5
                                            startAngle: -90; sweepAngle: 220
                                        }
                                    }

                                    RotationAnimation on rotation {
                                        running: root.visible && stepRow.isActive
                                        from: 0; to: 360
                                        duration: 900
                                        loops: Animation.Infinite
                                    }
                                }
                            }

                            // Pending: hollow ring @ 30%
                            Rectangle {
                                visible: !stepRow.isDone && !stepRow.isActive && !stepRow.isFailed && !stepRow.isSkipped
                                anchors.centerIn: parent
                                width: 11; height: 11; radius: 5.5
                                color: "transparent"
                                border.width: 1.5
                                border.color: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.30)
                            }

                            // Failed: error badge with X
                            Rectangle {
                                visible: stepRow.isFailed
                                anchors.fill: parent
                                radius: 7.5
                                color: Theme.m3Error

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: "close"
                                    size: 11
                                    filled: true
                                    color: Theme.m3OnError
                                }
                            }

                            // Skipped: muted dash
                            Rectangle {
                                visible: stepRow.isSkipped
                                anchors.centerIn: parent
                                width: 11; height: 11; radius: 5.5
                                color: "transparent"
                                border.width: 1.5
                                border.color: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.36)

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 5; height: 1.5; radius: 0.75
                                    color: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.45)
                                }
                            }
                        }
                    }

                    // Step title
                    Text {
                        id: stepTitleText
                        anchors.left: nodeCol.right
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: stepRow.title
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: stepRow.isActive ? Font.DemiBold : Font.Normal
                        font.strikeout: stepRow.isSkipped
                        elide: Text.ElideRight
                        color: {
                            if (stepRow.isFailed) return Theme.m3Error;
                            if (stepRow.isDone) return Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.55);
                            if (stepRow.isSkipped) return Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.40);
                            if (stepRow.isActive) return root.islandFg;
                            return Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.75);
                        }

                        SequentialAnimation on opacity {
                            running: root.visible && stepRow.isActive
                            loops: Animation.Infinite
                            NumberAnimation { from: 1.0; to: 0.62; duration: 1000; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.62; to: 1.0; duration: 1000; easing.type: Easing.InOutSine }
                            onRunningChanged: if (!running) stepTitleText.opacity = 1.0
                        }
                    }
                }
            }

            // =================================================================
            // SECONDARY ACTIVE AGENTS (compact switcher rows)
            // =================================================================
            ColumnLayout {
                visible: AntigravityService.secondaryAgents.length > 0
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: AntigravityService.secondaryAgents.slice(0, 3)

                    Rectangle {
                        id: secAgentRow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 28
                        radius: 10
                        color: secRowMouse.containsMouse ? root.islandChipBg : root.islandCardBg

                        readonly property var sSum: modelData.stepsSummary || null
                        readonly property int sTot: sSum ? (sSum.total || 0) : 0
                        readonly property real sFrac: (sSum && sTot > 0) ? ((sSum.percent || 0) / 100.0) : 0.0
                        readonly property string sOrb: (modelData.status === "needs_input")
                            ? "needs_input"
                            : ((modelData.status === "error") ? "error" : "thinking")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 10
                            spacing: 8

                            IslandOrb {
                                size: 15
                                active: root.visible
                                stateName: secAgentRow.sOrb
                                surfaceFg: root.islandFg
                            }

                            Text {
                                Layout.fillWidth: true
                                text: AntigravityService.workspaceLabel(modelData)
                                    + (modelData.focus ? ("  ·  " + modelData.focus) : "")
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: root.islandFgMuted
                                elide: Text.ElideRight
                            }

                            IslandProgressBar {
                                barWidth: 36
                                barHeight: 4
                                value: secAgentRow.sFrac
                                indeterminate: secAgentRow.sTot === 0
                                active: root.visible
                                trackColor: root.islandHairline
                                fillColor: Theme.m3Primary
                            }
                        }

                        MouseArea {
                            id: secRowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AntigravityService.selectAgent(modelData.conversationId)
                        }
                    }
                }
            }

            // =================================================================
            // SUBAGENTS CHIP ROW + TELEMETRY FOOTER
            // =================================================================
            Flow {
                visible: root.activeSubagents.length > 0
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: root.activeSubagents.slice(0, 4)

                    Rectangle {
                        required property var modelData
                        readonly property bool subRunning: modelData.status === "running"
                        implicitWidth: subChipRow.implicitWidth + 14
                        implicitHeight: 22
                        radius: 11
                        color: root.islandCardBg

                        Row {
                            id: subChipRow
                            anchors.centerIn: parent
                            spacing: 5

                            Rectangle {
                                width: 6; height: 6; radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: subRunning ? Theme.m3Primary : root.islandFgDim
                            }

                            MaterialIcon {
                                icon: "smart_toy"
                                size: 12
                                color: root.islandFgMuted
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: modelData.focus || AntigravityService.workspaceLabel(modelData)
                                font.family: Theme.fontSans
                                font.pixelSize: 11
                                color: root.islandFgMuted
                                elide: Text.ElideRight
                                width: Math.min(implicitWidth, 140)
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
            }

            // Subtle telemetry footer
            RowLayout {
                visible: agSec.totalTokens > 0 || agSec.totalToolCalls > 0
                Layout.fillWidth: true

                Text {
                    text: AntigravityService.formatTokens(agSec.totalTokens) + " tokens  ·  "
                        + agSec.totalToolCalls + (agSec.totalToolCalls === 1 ? " tool" : " tools")
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    color: root.islandFgDim
                }

                Item { Layout.fillWidth: true }

                Text {
                    visible: agSec.conv !== null
                    text: "Open ↗"
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: openLinkMouse.containsMouse ? Theme.m3Primary : root.islandFgDim

                    MouseArea {
                        id: openLinkMouse
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AntigravityService.focusAntigravityWindow()
                    }
                }
            }
        }
    }
}
