import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Widgets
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
    readonly property color islandBorder: Qt.rgba(islandFg.r, islandFg.g, islandFg.b, Theme.isLight ? 0.16 : 0.18)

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
    readonly property string leftGroup: (leftKind === "orb" || leftKind === "orb_done") ? "orb" : leftKind
    readonly property string rightGroup: isMediaMode ? "media" : (isAgentMode ? "agent" : "none")

    readonly property string effectiveArtUrl: (hasBanner && banner.kind === "media" && banner.artUrl !== "")
        ? banner.artUrl
        : SystemService.mediaArtUrl
    property string _cachedArtUrl: ""
    onEffectiveArtUrlChanged: {
        if (effectiveArtUrl !== "") {
            _cachedArtUrl = effectiveArtUrl;
            _artSpring = { x: 0.82, v: 1.2 };
            _artScale = 0.82;
            _animRunning = true;
        }
    }
    readonly property string displayArtUrl: effectiveArtUrl !== "" ? effectiveArtUrl : _cachedArtUrl

    // Agent progress summary (cached while agent exits so compact slot doesn't flash during fade-out)
    readonly property var agentSum: (AntigravityService.primaryAgent && AntigravityService.primaryAgent.stepsSummary)
        ? AntigravityService.primaryAgent.stepsSummary
        : null
    readonly property int agentStepsTotal: agentSum ? (agentSum.total || 0) : 0
    readonly property real agentStepsFrac: (agentSum && agentStepsTotal > 0)
        ? Math.max(0.0, Math.min(1.0, (agentSum.percent || 0) / 100.0))
        : 0.0
    readonly property bool agentWorking: AntigravityService.primaryOrbState === "thinking"
        || AntigravityService.primaryOrbState === "tool"

    property int _cachedAgentStepsTotal: 0
    property real _cachedAgentStepsFrac: 0.0
    property bool _cachedAgentWorking: false
    property string _cachedAgentOrbState: "thinking"

    function _refreshAgentCache() {
        if (AntigravityService.primaryAgent) {
            _cachedAgentStepsTotal = agentStepsTotal;
            _cachedAgentStepsFrac = agentStepsFrac;
            _cachedAgentWorking = agentWorking;
            _cachedAgentOrbState = AntigravityService.primaryOrbState;
        }
    }
    onAgentStepsTotalChanged: _refreshAgentCache()
    onAgentStepsFracChanged: _refreshAgentCache()
    onAgentWorkingChanged: _refreshAgentCache()

    Connections {
        target: AntigravityService
        function onPrimaryAgentChanged() { root._refreshAgentCache(); }
        function onPrimaryOrbStateChanged() { root._refreshAgentCache(); }
    }

    readonly property int displayAgentStepsTotal: AntigravityService.primaryAgent ? agentStepsTotal : _cachedAgentStepsTotal
    readonly property real displayAgentStepsFrac: AntigravityService.primaryAgent ? agentStepsFrac : _cachedAgentStepsFrac
    readonly property bool displayAgentWorking: AntigravityService.primaryAgent ? agentWorking : _cachedAgentWorking
    readonly property string displayAgentOrbState: AntigravityService.primaryAgent ? AntigravityService.primaryOrbState : _cachedAgentOrbState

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

    // Smoothly interpolated slot insets so centerViewport never jumps or clips mid-transition
    readonly property real _lFrac: Math.max(0.0, Math.min(1.0, _leftScale))
    readonly property real _rFrac: Math.max(0.0, Math.min(1.0, _rightScale))
    readonly property real _effPadH: 13.0 + (7.0 - 13.0) * Math.max(_lFrac, _rFrac)
    readonly property real _effLeftInset: _effPadH + _lFrac * 28.0
    readonly property real _effRightInset: _effPadH + _rFrac * 28.0

    // Per-variant cross-morph state for Left Slot ("art" | "orb" | "step_check" | "question")
    // Keeps outgoing glyph visible during collapse-to-idle AND smoothly cross-morphs between activities/banners
    property string _prevLeftGroup: "none"
    property string _targetLeftGroup: "none"
    property real _lArtVal: 0.0
    property var _lArtSp: ({ x: 0.0, v: 0.0 })
    property real _lArtDir: 0.0
    property real _lArtDelay: 0.0

    property real _lOrbVal: 0.0
    property var _lOrbSp: ({ x: 0.0, v: 0.0 })
    property real _lOrbDir: 0.0
    property real _lOrbDelay: 0.0

    property real _lStepVal: 0.0
    property var _lStepSp: ({ x: 0.0, v: 0.0 })
    property real _lStepDir: 0.0
    property real _lStepDelay: 0.0

    property real _lQuestVal: 0.0
    property var _lQuestSp: ({ x: 0.0, v: 0.0 })
    property real _lQuestDir: 0.0
    property real _lQuestDelay: 0.0

    // Per-variant cross-morph state for Right Slot ("media" | "agent")
    property string _prevRightGroup: "none"
    property string _targetRightGroup: "none"
    property real _rMediaVal: 0.0
    property var _rMediaSp: ({ x: 0.0, v: 0.0 })
    property real _rMediaDir: 0.0
    property real _rMediaDelay: 0.0

    property real _rAgentVal: 0.0
    property var _rAgentSp: ({ x: 0.0, v: 0.0 })
    property real _rAgentDir: 0.0
    property real _rAgentDelay: 0.0

    property string _prevMode: "idle"

    function _snapLeftGroup(g) {
        _targetLeftGroup = g;
        const setOne = (active) => active ? 1.0 : 0.0;
        _lArtVal = setOne(g === "art"); _lArtSp = { x: _lArtVal, v: 0.0 }; _lArtDir = 0.0; _lArtDelay = 0.0;
        _lOrbVal = setOne(g === "orb"); _lOrbSp = { x: _lOrbVal, v: 0.0 }; _lOrbDir = 0.0; _lOrbDelay = 0.0;
        _lStepVal = setOne(g === "step_check"); _lStepSp = { x: _lStepVal, v: 0.0 }; _lStepDir = 0.0; _lStepDelay = 0.0;
        _lQuestVal = setOne(g === "question"); _lQuestSp = { x: _lQuestVal, v: 0.0 }; _lQuestDir = 0.0; _lQuestDelay = 0.0;
    }

    function _snapRightGroup(g) {
        _targetRightGroup = g;
        _rMediaVal = (g === "media") ? 1.0 : 0.0; _rMediaSp = { x: _rMediaVal, v: 0.0 }; _rMediaDir = 0.0; _rMediaDelay = 0.0;
        _rAgentVal = (g === "agent") ? 1.0 : 0.0; _rAgentSp = { x: _rAgentVal, v: 0.0 }; _rAgentDir = 0.0; _rAgentDelay = 0.0;
    }

    function _snapAllToRest() {
        _wSpring = { x: targetPillWidth, v: 0.0 };
        _curWidth = targetPillWidth;
        _lSpring = { x: showLeftSlot ? 1.0 : 0.0, v: 0.0 };
        _leftScale = _lSpring.x;
        _rSpring = { x: showRightSlot ? 1.0 : 0.0, v: 0.0 };
        _rightScale = _rSpring.x;
        _rightDelay = 0.0;
        _prevLeftGroup = leftGroup;
        _prevRightGroup = rightGroup;
        _prevMode = mode;
        _snapLeftGroup(leftGroup);
        _snapRightGroup(rightGroup);
        IslandService.compactTargetWidth = targetPillWidth;
        if (!IslandService.morphActive) {
            IslandService.compactWidth = Math.round(_curWidth);
        }
    }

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

    // Sync width into IslandService so DynamicIslandExpanded morphs from/to exact same rect
    onTargetPillWidthChanged: {
        IslandService.compactTargetWidth = targetPillWidth;
        if (IslandService.morphActive) {
            _wSpring = { x: targetPillWidth, v: 0.0 };
            _curWidth = targetPillWidth;
            IslandService.compactWidth = targetPillWidth;
        } else {
            _animRunning = true;
        }
    }
    onShowLeftSlotChanged: {
        if (IslandService.morphActive) _snapAllToRest();
        else _animRunning = true;
    }
    onShowRightSlotChanged: {
        if (IslandService.morphActive) {
            _snapAllToRest();
        } else {
            _rightDelay = showRightSlot ? 0.060 : 0.0;
            _animRunning = true;
        }
    }

    onModeChanged: {
        const prev = _prevMode;
        _prevMode = mode;
        if (IslandService.morphActive) {
            _snapAllToRest();
            return;
        }
        // Subtle organic liquid breath when switching directly between Music and Agents
        if ((prev === "media" && mode === "antigravity") || (prev === "antigravity" && mode === "media")) {
            pillSpring.kick(0.55, -0.35);
        }
    }

    onLeftGroupChanged: {
        const next = leftGroup;
        _prevLeftGroup = next;
        if (IslandService.morphActive) {
            _snapLeftGroup(next);
            return;
        }
        if (next === "none") {
            // Keep outgoing glyph rendered while leftSlot shrinks cleanly to 0
            return;
        }
        if (_leftScale < 0.08 || _targetLeftGroup === "none") {
            // Slot is entering from idle — snap active glyph to 1 so leftSlot pops cleanly once
            _snapLeftGroup(next);
            return;
        }
        if (_targetLeftGroup !== next) {
            // Cross-morph outgoing (-1 = exit upward) and incoming (+1 = enter from below, 35ms overlap)
            _targetLeftGroup = next;
            _lArtDir = (next === "art") ? 1.0 : -1.0;
            _lOrbDir = (next === "orb") ? 1.0 : -1.0;
            _lStepDir = (next === "step_check") ? 1.0 : -1.0;
            _lQuestDir = (next === "question") ? 1.0 : -1.0;

            _lArtDelay = (next === "art") ? 0.035 : 0.0;
            _lOrbDelay = (next === "orb") ? 0.035 : 0.0;
            _lStepDelay = (next === "step_check") ? 0.035 : 0.0;
            _lQuestDelay = (next === "question") ? 0.035 : 0.0;
            _animRunning = true;
        }
    }

    onRightGroupChanged: {
        const next = rightGroup;
        _prevRightGroup = next;
        if (IslandService.morphActive) {
            _snapRightGroup(next);
            return;
        }
        if (next === "none") {
            // Keep outgoing glyph rendered while rightSlot shrinks cleanly to 0
            return;
        }
        if (_rightScale < 0.08 || _targetRightGroup === "none") {
            // Slot is entering from idle — snap active glyph to 1 so rightSlot pops cleanly once
            _snapRightGroup(next);
            return;
        }
        if (_targetRightGroup !== next) {
            // Cross-morph Music visualizer <-> Agent progress ring, rippled 50ms behind left slot
            _targetRightGroup = next;
            _rMediaDir = (next === "media") ? 1.0 : -1.0;
            _rAgentDir = (next === "agent") ? 1.0 : -1.0;
            _rMediaDelay = (next === "media") ? 0.075 : 0.035;
            _rAgentDelay = (next === "agent") ? 0.075 : 0.035;
            _animRunning = true;
        }
    }

    Connections {
        target: IslandService
        function onMorphActiveChanged() {
            if (IslandService.morphActive) {
                // Keep bar geometry silently synced to settled targets while expanded overlay owns the morph
                root._snapAllToRest();
                root._animRunning = false;
            }
        }
    }

    Component.onCompleted: {
        if (effectiveArtUrl !== "") _cachedArtUrl = effectiveArtUrl;
        _refreshAgentCache();
        _snapAllToRest();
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
            if (!IslandService.morphActive) {
                IslandService.compactWidth = Math.round(root._curWidth);
            }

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

            // Per-variant cross-morph springs (Music <-> Agent <-> Peek icons)
            const swapInOmega = 17.5;
            const swapInZeta = GlassPhysics._z(0.62, b);
            const swapOutOmega = 21.0;
            const swapOutZeta = 0.94;

            function stepSlotVariant(sp, targetVal, delayVal) {
                if (delayVal > 0.0) {
                    return { moved: true, delay: Math.max(0.0, delayVal - dt), val: sp.x };
                }
                const entering = targetVal > 0.5;
                const m = GlassPhysics.stepSpring(sp, targetVal, entering ? swapInOmega : swapOutOmega, entering ? swapInZeta : swapOutZeta, dt);
                return { moved: m, delay: 0.0, val: Math.max(0.0, sp.x) };
            }

            const la = stepSlotVariant(root._lArtSp, root._targetLeftGroup === "art" ? 1.0 : 0.0, root._lArtDelay);
            root._lArtDelay = la.delay; root._lArtVal = la.val; if (la.moved) moving = true;

            const lo = stepSlotVariant(root._lOrbSp, root._targetLeftGroup === "orb" ? 1.0 : 0.0, root._lOrbDelay);
            root._lOrbDelay = lo.delay; root._lOrbVal = lo.val; if (lo.moved) moving = true;

            const ls = stepSlotVariant(root._lStepSp, root._targetLeftGroup === "step_check" ? 1.0 : 0.0, root._lStepDelay);
            root._lStepDelay = ls.delay; root._lStepVal = ls.val; if (ls.moved) moving = true;

            const lq = stepSlotVariant(root._lQuestSp, root._targetLeftGroup === "question" ? 1.0 : 0.0, root._lQuestDelay);
            root._lQuestDelay = lq.delay; root._lQuestVal = lq.val; if (lq.moved) moving = true;

            const rm = stepSlotVariant(root._rMediaSp, root._targetRightGroup === "media" ? 1.0 : 0.0, root._rMediaDelay);
            root._rMediaDelay = rm.delay; root._rMediaVal = rm.val; if (rm.moved) moving = true;

            const ra = stepSlotVariant(root._rAgentSp, root._targetRightGroup === "agent" ? 1.0 : 0.0, root._rAgentDelay);
            root._rAgentDelay = ra.delay; root._rAgentVal = ra.val; if (ra.moved) moving = true;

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
        border.width: 1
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
            enabled: !IslandService.isExpanded
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    ShellState.togglePopover("calendar");
                } else {
                    IslandService.compactWidth = Math.round(root._curWidth);
                    IslandService.compactTargetWidth = root.targetPillWidth;
                    root.activated(root.width * 0.5, root.height * 0.5);
                    ShellState.togglePopover("island");
                }
            }
        }

        // LEFT SLOT (20x20 glyph: circular album art, Antigravity symbol, or peek override icon)
        Item {
            id: leftSlot
            anchors.left: parent.left
            anchors.leftMargin: root._effPadH
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            visible: root._leftScale > 0.02
            opacity: Math.min(1.0, root._leftScale)
            scale: root._leftScale

            // Circular Album Art (20x20, hardware ClippingRectangle for sharp native-pixel rendering)
            ClippingRectangle {
                id: artBox
                anchors.centerIn: parent
                width: 20
                height: 20
                radius: 10
                color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.20)
                visible: root._lArtVal > 0.01
                opacity: Math.min(1.0, root._lArtVal)
                scale: (0.45 + 0.55 * root._lArtVal) * root._artScale
                transform: Translate {
                    y: (1.0 - Math.min(1.0, root._lArtVal)) * (root._lArtDir * 7.0)
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "music_note"
                    size: 12
                    color: Theme.m3Primary
                    visible: root.displayArtUrl === "" || artImg.status !== Image.Ready
                }

                Image {
                    id: artImg
                    anchors.fill: parent
                    source: root.displayArtUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: false
                    mipmap: false
                    sourceSize.width: Math.max(20, Math.round(20 * Screen.devicePixelRatio))
                    sourceSize.height: Math.max(20, Math.round(20 * Screen.devicePixelRatio))
                    visible: root.displayArtUrl !== "" && status === Image.Ready
                }
            }

            // Antigravity symbol indicator
            IslandOrb {
                anchors.centerIn: parent
                size: 20
                visible: root._lOrbVal > 0.01
                opacity: Math.min(1.0, root._lOrbVal)
                scale: 0.45 + 0.55 * root._lOrbVal
                transform: Translate {
                    y: (1.0 - Math.min(1.0, root._lOrbVal)) * (root._lOrbDir * 7.0)
                }
                active: visible && !IslandService.morphActive
                stateName: root.leftKind === "orb_done" ? "done" : AntigravityService.primaryOrbState
                surfaceFg: root.islandFg
            }

            // Step Completed Checkmark
            MaterialIcon {
                anchors.centerIn: parent
                visible: root._lStepVal > 0.01
                opacity: Math.min(1.0, root._lStepVal)
                scale: 0.45 + 0.55 * root._lStepVal
                transform: Translate {
                    y: (1.0 - Math.min(1.0, root._lStepVal)) * (root._lStepDir * 7.0)
                }
                icon: "check_circle"
                size: 16
                color: Theme.m3Primary
            }

            // Question Pulsing Help Icon
            Item {
                id: qWrap
                anchors.centerIn: parent
                width: 20
                height: 20
                visible: root._lQuestVal > 0.01
                opacity: Math.min(1.0, root._lQuestVal)
                scale: 0.45 + 0.55 * root._lQuestVal
                transform: Translate {
                    y: (1.0 - Math.min(1.0, root._lQuestVal)) * (root._lQuestDir * 7.0)
                }

                MaterialIcon {
                    id: qIcon
                    anchors.centerIn: parent
                    icon: "help"
                    size: 16
                    color: Theme.m3Tertiary

                    SequentialAnimation on scale {
                        running: qWrap.visible && !IslandService.morphActive
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 1.22; duration: 520; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 1.22; to: 1.0; duration: 520; easing.type: Easing.InOutSine }
                    }
                }
            }
        }

        // CENTER SLOT: Clock <-> Peek Banner vertical scroll viewport
        Item {
            id: centerViewport
            anchors.verticalCenter: parent.verticalCenter
            x: root._effLeftInset
            width: Math.max(40, pillSurface.width - root._effLeftInset - root._effRightInset)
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
            anchors.rightMargin: root._effPadH
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            visible: root._rightScale > 0.02
            opacity: Math.min(1.0, root._rightScale)
            scale: root._rightScale

            // Media 4-bar faux visualizer (tap directly pauses/plays!)
            IslandFauxVisualizer {
                anchors.centerIn: parent
                visible: root._rMediaVal > 0.01
                opacity: Math.min(1.0, root._rMediaVal)
                scale: 0.45 + 0.55 * root._rMediaVal
                transform: Translate {
                    y: (1.0 - Math.min(1.0, root._rMediaVal)) * (root._rMediaDir * 7.0)
                }
                active: visible && !IslandService.morphActive
                playing: SystemService.mediaPlaying
                barColor: Theme.m3Primary
                pausedColor: Qt.rgba(root.islandFg.r, root.islandFg.g, root.islandFg.b, 0.34)
                clickable: root.isMediaMode && !IslandService.morphActive
                onToggled: {
                    if (SystemService.activePlayer) {
                        SystemService.activePlayer.togglePlaying();
                    }
                }
            }

            // Antigravity circular task progress ring / breathing working dot (same 20x20 footprint)
            IslandCircularProgress {
                anchors.centerIn: parent
                visible: root._rAgentVal > 0.01
                opacity: Math.min(1.0, root._rAgentVal)
                scale: 0.45 + 0.55 * root._rAgentVal
                transform: Translate {
                    y: (1.0 - Math.min(1.0, root._rAgentVal)) * (root._rAgentDir * 7.0)
                }
                active: visible && !IslandService.morphActive
                size: 18
                strokeWidth: 2.4
                value: root.displayAgentStepsFrac
                indeterminate: root.displayAgentStepsTotal === 0
                working: root.displayAgentWorking
                trackColor: root.islandTrack
                fillColor: (root.displayAgentOrbState === "needs_input")
                    ? Theme.m3Tertiary
                    : ((root.displayAgentOrbState === "error") ? Theme.m3Error : Theme.m3Primary)
            }
        }
    }
}
