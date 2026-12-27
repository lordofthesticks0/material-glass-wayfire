import QtQuick
import QtQuick.Window
import QtQuick.Effects
import "../services"

Item {
    id: root

    // Existing surface API (preserved for all callers)
    property bool elevated: false
    property bool widgetSurface: false
    property real borderAlpha: 0.22
    property bool showSpecular: true
    property real radius: Theme.radiusLg
    property color color: widgetSurface ? Theme.glassWidgetBg : (elevated ? Theme.glassElevated : Theme.glassBg)

    property var backdrop: null
    property bool liquidGlass: ShellState.liquidGlassEnabled
    property bool barMode: false
    property real windowOffsetX: 0
    property real windowOffsetY: 0
    property string surfaceNamespace: ""

    // New bilalgursen/liquid-glass surface & bouncy physics API
    property string surface: ""            // "" inherits GlassConfig.surfaceStyle ("hybrid"|"frosted"|"clear"|"liquid")
    property bool interactive: false       // Hover droplet wobble + press swell + stronger press glow
    property bool pullable: false          // Elastic gel drag pull + volume-preserving stretch + snap-back
    property bool pressGlow: !barMode      // Passive press internal luminance glow + soft white press pool
    property bool bouncyReveal: false      // Dual-axis asymmetric liquid spring reveal + directional slide + arrival glow
    property bool revealed: true           // Drives bouncyReveal open/close state
    property int revealEdge: Item.Top      // Item.Top | Item.TopLeft | Item.TopRight | Item.Bottom | Item.Center
    property real slideX: 0                // External horizontal slide offset (keeps transform owned by GlassCard)
    property real slideY: 0                // External vertical slide offset (keeps transform owned by GlassCard)

    // Live-bound GlassConfig parameters smoothly blended between Dark & Light profiles via Theme.lightProgress
    readonly property int _cfgRev: GlassConfig.revision
    readonly property real _lp: Theme.lightProgress
    readonly property real _darkP: 1.0 - _lp
    readonly property string _activeMode: Theme.effectiveMode

    function _blendNum(key, fallback) {
        const d = GlassConfig.valForMode("dark", key, fallback);
        const l = GlassConfig.valForMode("light", key, fallback);
        return d + (l - d) * _lp;
    }

    function _modeBool(key, fallback) {
        return !!GlassConfig.valForMode(_activeMode, key, fallback);
    }

    readonly property string _effectiveStyle: (root.surface !== "")
        ? root.surface
        : ((_cfgRev >= 0) ? GlassConfig.valForMode(_activeMode, "surfaceStyle", "hybrid") : "hybrid")
    readonly property int _styleInt: (_effectiveStyle === "frosted") ? 1
        : (_effectiveStyle === "clear") ? 2
        : (_effectiveStyle === "liquid") ? 3 : 0

    readonly property real _squircleSmooth: ((_cfgRev >= 0) ? _blendNum("squircleSmoothing", 100) : 100) / 100.0
    readonly property real _tintAmount: (_cfgRev >= 0) ? _blendNum("tintAmount", 0.5) : 0.5

    readonly property real _bezelWidth: (_cfgRev >= 0) ? _blendNum("bezelWidth", 20) : 20
    readonly property real _refraction: (_cfgRev >= 0) ? _blendNum("refraction", 1.0) : 1.0
    readonly property real _dispersion: (_cfgRev >= 0) ? _blendNum("dispersion", 0.16) : 0.16
    readonly property real _blurRadius: (_cfgRev >= 0) ? _blendNum("blurRadius", 10) : 10
    readonly property real _frostGamma: (_cfgRev >= 0) ? _blendNum("frostGamma", 0.8) : 0.8
    readonly property bool _highQualityFrost: (_cfgRev >= 0) ? _modeBool("highQualityFrost", false) : false
    readonly property real _saturation: (_cfgRev >= 0) ? _blendNum("saturation", 1.3) : 1.3
    readonly property real _adaptiveScrim: (_cfgRev >= 0) ? _blendNum("adaptiveScrim", 0.12) : 0.12

    readonly property real _toneLift: (_cfgRev >= 0) ? _blendNum("toneLift", 0.118) : 0.118
    readonly property real _toneGain: (_cfgRev >= 0) ? _blendNum("toneGain", 0.62) : 0.62
    readonly property real _toneCurve: (_cfgRev >= 0) ? _blendNum("toneCurve", 0.34) : 0.34

    readonly property real _shine: (_cfgRev >= 0) ? _blendNum("shine", 0.41) : 0.41
    readonly property real _sheen: (_cfgRev >= 0) ? _blendNum("sheen", 0.085) : 0.085
    readonly property real _hairline: (_cfgRev >= 0) ? _blendNum("hairline", 0.44) : 0.44
    readonly property real _hairlineCap: (_cfgRev >= 0) ? _blendNum("hairlineCap", 0.0) : 0.0
    readonly property real _rimIntensity: (_cfgRev >= 0) ? _blendNum("rimIntensity", 0.55) : 0.55
    readonly property real _innerShading: (_cfgRev >= 0) ? _blendNum("innerShading", 0.10) : 0.10
    readonly property real _topReflection: (_cfgRev >= 0) ? _blendNum("topReflection", 0.28) : 0.28
    readonly property real _fresnel: (_cfgRev >= 0) ? _blendNum("fresnel", 0.04) : 0.04
    readonly property real _caustic: (_cfgRev >= 0) ? _blendNum("caustic", 0.08) : 0.08
    readonly property real _bezelShine: (_cfgRev >= 0) ? _blendNum("bezelShine", 0.18) : 0.18
    readonly property real _accentRim: (_cfgRev >= 0) ? _blendNum("accentRim", 0.16) : 0.16
    readonly property real _pointerFollow: (_cfgRev >= 0) ? _blendNum("pointerFollow", 1.0) : 1.0

    readonly property bool _timeOfDayEnabled: (_cfgRev >= 0) ? _modeBool("timeOfDayEnabled", true) : true
    readonly property real _timeOfDayColorStrength: (_cfgRev >= 0) ? _blendNum("timeOfDayColorStrength", 0.35) : 0.35
    readonly property bool _timeOfDayDynamicShadow: (_cfgRev >= 0) ? _modeBool("timeOfDayDynamicShadow", true) : true

    readonly property bool _mirrorEnabled: (_cfgRev >= 0) ? _modeBool("mirrorEnabled", true) : true
    readonly property real _mirrorLine: (_cfgRev >= 0) ? _blendNum("mirrorLine", 1.0) : 1.0
    readonly property real _mirrorBand: (_cfgRev >= 0) ? _blendNum("mirrorBand", 0.70) : 0.70
    readonly property real _mirrorReach: (_cfgRev >= 0) ? _blendNum("mirrorReach", 56) : 56
    readonly property real _mirrorGain: (_cfgRev >= 0) ? _blendNum("mirrorGain", 1.8) : 1.8

    readonly property bool _bouncy: (_cfgRev >= 0) ? _modeBool("bouncy", true) : true
    readonly property real _bounceIntensity: (_cfgRev >= 0) ? _blendNum("bounceIntensity", 1.0) : 1.0
    readonly property bool _pressGlowEnabled: (_cfgRev >= 0) ? _modeBool("pressGlow", true) : true
    readonly property real _pressGlowStrength: (_cfgRev >= 0) ? _blendNum("pressGlowStrength", 1.0) : 1.0
    readonly property real _pressLightStrength: (_cfgRev >= 0) ? _blendNum("pressLightStrength", 0.18) : 0.18
    readonly property bool _pullEnabled: (_cfgRev >= 0) ? _modeBool("pullEnabled", true) : true

    readonly property real _shadowOpacity: (_cfgRev >= 0) ? _blendNum("shadowOpacity", 0.22) : 0.22
    readonly property real _shadowBlur: (_cfgRev >= 0) ? _blendNum("shadowBlur", 24) : 24
    readonly property real _shadowOffsetY: (_cfgRev >= 0) ? _blendNum("shadowOffsetY", 8) : 8
    readonly property int _step: (_cfgRev >= 0) ? GlassConfig.valForMode(_activeMode, "step", 9) : 9

    // Blend configured tint with subtle Material 3 surface container harmony
    readonly property color _darkBaseTint: (_cfgRev >= 0) ? GlassConfig.tintForMode("dark") : Qt.rgba(0.09, 0.11, 0.15, 0.14)
    readonly property color _lightBaseTint: (_cfgRev >= 0) ? GlassConfig.tintForMode("light") : Qt.rgba(1.0, 1.0, 1.0, 0.08)
    readonly property real _darkTintR: _darkBaseTint.r * 0.65 + Theme.m3SurfaceContainer.r * 0.35
    readonly property real _darkTintG: _darkBaseTint.g * 0.65 + Theme.m3SurfaceContainer.g * 0.35
    readonly property real _darkTintB: _darkBaseTint.b * 0.65 + Theme.m3SurfaceContainer.b * 0.35
    readonly property real _lightTintR: _lightBaseTint.r * 0.65 + Theme.m3SurfaceContainer.r * 0.35
    readonly property real _lightTintG: _lightBaseTint.g * 0.65 + Theme.m3SurfaceContainer.g * 0.35
    readonly property real _lightTintB: _lightBaseTint.b * 0.65 + Theme.m3SurfaceContainer.b * 0.35
    readonly property color _tintColor: Qt.rgba(
        _darkTintR * _darkP + _lightTintR * _lp,
        _darkTintG * _darkP + _lightTintG * _lp,
        _darkTintB * _darkP + _lightTintB * _lp,
        _darkBaseTint.a * _darkP + _lightBaseTint.a * _lp
    )

    readonly property string _resolvedSurfaceNs: {
        if (root.surfaceNamespace !== "") return root.surfaceNamespace;
        if (root.backdrop && root.backdrop.surfaceNamespace) return root.backdrop.surfaceNamespace;
        return "";
    }
    readonly property string _resolvedOutputName: {
        if (root.backdrop && root.backdrop.effectiveScreen && root.backdrop.effectiveScreen.name) {
            return root.backdrop.effectiveScreen.name;
        }
        const win = root.Window.window;
        if (win && win.screen && win.screen.name) {
            return win.screen.name;
        }
        return "";
    }

    readonly property bool _isRendered: root.visible && root.opacity > 0.001
    readonly property bool useCompositorGlass: root.liquidGlass && GlassBridge.connected && _resolvedSurfaceNs !== ""
    readonly property bool useShader: liquidGlass && !useCompositorGlass && backdrop !== null && backdrop.ready
    readonly property real _padPx: root.barMode ? 0.0 : 4.0

    // Size-adaptive bilalgursen bezel & pull clamping (scales effortlessly from 34px TopBar to 600px modals)
    readonly property real _shorter: barMode ? Math.max(2, height) : Math.max(2, Math.min(width, height))
    readonly property bool _isFrosted: _styleInt === 1
    readonly property bool _isClear: _styleInt === 2
    readonly property bool _isLiquid: _styleInt === 3

    readonly property real _frostedMore: _isFrosted ? (GlassPhysics.clamp(_tintAmount, 0.0, 1.0) - 0.5) : 0.0
    readonly property real _frostedRange: 1.0 - (_darkP > 0.5 ? 0.3 : 0.5) * _frostedMore

    readonly property real _effBezelPx: Math.min(
        _bezelWidth * (_isClear ? 1.4 : (_isLiquid ? 1.35 : 1.0)),
        _shorter * (_isClear ? 0.36 : 0.25)
    )
    readonly property real _effPull: Math.min(
        _refraction * (_isClear ? 1.3 : 1.0),
        120.0 / _shorter
    )
    readonly property real _effBlurSigma: _isClear
        ? (_blurRadius * 0.15)
        : (_isFrosted ? Math.max(0.0, _blurRadius * (1.0 + 0.8 * _frostedMore)) : _blurRadius)
    readonly property real _effDispersion: _isClear ? Math.max(_dispersion, 0.22) : _dispersion
    readonly property real _effDim: _isClear ? (_adaptiveScrim * 0.6) : 0.0
    readonly property real _effKitLightMix: _isLiquid ? 1.0 : ((_styleInt === 0) ? _darkP : 0.0)
    readonly property real _effHairline: (_styleInt === 0) ? (_hairline * _lp) : _hairline

    readonly property real _effLift: (_isClear || _isLiquid) ? 0.0
        : (_isFrosted && _frostedMore !== 0.0 && _lp > 0.5 ? GlassPhysics.clamp(_toneLift * (1.0 + 0.5 * _frostedMore), 0.0, 0.9) : _toneLift)
    readonly property real _effGain: (_isClear || _isLiquid) ? 1.0 : (_toneGain * _frostedRange)
    readonly property real _effCurve: (_isClear || _isLiquid) ? 0.0 : (_toneCurve * _frostedRange)
    readonly property real _effSaturation: _isClear ? 1.0 : (_saturation * (1.0 - 0.4 * _frostedMore))

    // Screen-space UV tracking for the padded ShaderEffect quad
    readonly property real _scrW: (backdrop && backdrop.screenW > 0) ? backdrop.screenW : 1536
    readonly property real _scrH: (backdrop && backdrop.screenH > 0) ? backdrop.screenH : 864
    readonly property real _dpr: Math.max(1.0, Screen.devicePixelRatio || 1.0)

    property real _uvX0: 0
    property real _uvY0: 0
    property real _uvX1: 1
    property real _uvY1: 1
    property real _centerUvX: 0.5
    property real _centerUvY: 0.5
    property real _cardRectX: 0
    property real _cardRectY: 0
    property real _cardRectW: 0
    property real _cardRectH: 0
    property real _parentOpacityMul: 1.0
    property int _bridgeCardId: 0
    property string _bridgeRegisteredOut: ""
    property string _bridgeRegisteredNs: ""

    function _updateParentOpacity() {
        let mul = 1.0;
        let p = root.parent;
        while (p) {
            if (!p.visible) {
                mul = 0.0;
                break;
            }
            mul *= p.opacity;
            p = p.parent;
        }
        _parentOpacityMul = mul;
    }

    function updateScreenCoords() {
        if (!root.visible || root.width < 1 || root.height < 1) return;
        const pad = root._padPx;
        const p0 = root.mapToItem(null, -pad, -pad);
        const p1 = root.mapToItem(null, root.width + pad, root.height + pad);
        if (p0 && p1) {
            const x0 = p0.x + windowOffsetX;
            const y0 = p0.y + windowOffsetY;
            const x1 = p1.x + windowOffsetX;
            const y1 = p1.y + windowOffsetY;
            _uvX0 = x0 / _scrW;
            _uvY0 = y0 / _scrH;
            _uvX1 = x1 / _scrW;
            _uvY1 = y1 / _scrH;
            _centerUvX = ((x0 + x1) * 0.5) / _scrW;
            _centerUvY = ((y0 + y1) * 0.5) / _scrH;
        }
        const c0 = root.mapToItem(null, 0, 0);
        const c1 = root.mapToItem(null, root.width, root.height);
        if (c0 && c1) {
            _cardRectX = c0.x + windowOffsetX;
            _cardRectY = c0.y + windowOffsetY;
            _cardRectW = Math.max(0, c1.x - c0.x);
            _cardRectH = Math.max(0, c1.y - c0.y);
        }
    }

    onXChanged: updateScreenCoords()
    onYChanged: updateScreenCoords()
    onWidthChanged: updateScreenCoords()
    onHeightChanged: updateScreenCoords()
    onSlideXChanged: updateScreenCoords()
    onSlideYChanged: updateScreenCoords()
    onWindowOffsetXChanged: updateScreenCoords()
    onWindowOffsetYChanged: updateScreenCoords()
    onVisibleChanged: {
        _updateParentOpacity();
        if (visible) Qt.callLater(updateScreenCoords);
    }

    Connections {
        target: root.parent
        ignoreUnknownSignals: true
        function onXChanged() { root.updateScreenCoords() }
        function onYChanged() { root.updateScreenCoords() }
        function onWidthChanged() { root.updateScreenCoords() }
        function onHeightChanged() { root.updateScreenCoords() }
        function onOpacityChanged() { root._updateParentOpacity() }
        function onVisibleChanged() { root._updateParentOpacity(); if (root.visible) Qt.callLater(root.updateScreenCoords) }
    }

    Connections {
        target: root.parent ? root.parent.parent : null
        ignoreUnknownSignals: true
        function onXChanged() { root.updateScreenCoords() }
        function onYChanged() { root.updateScreenCoords() }
        function onWidthChanged() { root.updateScreenCoords() }
        function onHeightChanged() { root.updateScreenCoords() }
        function onOpacityChanged() { root._updateParentOpacity() }
        function onVisibleChanged() { root._updateParentOpacity(); if (root.visible) Qt.callLater(root.updateScreenCoords) }
    }

    Connections {
        target: root.Window.window
        ignoreUnknownSignals: true
        function onWidthChanged() { Qt.callLater(root.updateScreenCoords) }
        function onHeightChanged() { Qt.callLater(root.updateScreenCoords) }
    }

    // -------------------------------------------------------------------------
    // Analytical Damped Spring Engine (zero idle CPU when settled!)
    // -------------------------------------------------------------------------
    property real _animScaleX: 1.0
    property real _animScaleY: 1.0
    property real _animTx: 0.0
    property real _animTy: 0.0

    property real _glowLocalX: 0.0
    property real _glowLocalY: 0.0
    property real _glowRadiusPx: 80.0
    property real _glowAmount: 0.0

    property real _lightLocalX: 0.0
    property real _lightLocalY: 0.0
    property real _lightRadiusPx: 100.0
    property real _lightStrength: 0.0

    property real _pointerX: width * 0.5
    property real _pointerY: height * 0.5
    property real _aimMix: 0.0
    property bool _hovered: false
    property bool _pressed: false
    property real _pressStartX: 0.0
    property real _pressStartY: 0.0
    property real _dragNowX: 0.0
    property real _dragNowY: 0.0

    property bool _springsRunning: false
    property bool _springsInit: false
    property real _glowHold: 0.0
    property real _glowLevel: 0.0

    property var _sHoverX: ({ x: 0, v: 0 })
    property var _sHoverY: ({ x: 0, v: 0 })
    property var _sPress: ({ x: 0, v: 0 })
    property var _sPullX: ({ x: 0, v: 0 })
    property var _sPullY: ({ x: 0, v: 0 })
    property var _sOpenX: ({ x: 1, v: 0 })
    property var _sOpenY: ({ x: 1, v: 0 })
    property var _sOpenSlide: ({ x: 0, v: 0 })
    property var _sGlow: ({ x: 0, v: 0 })
    property var _sGlowSpread: ({ x: 0, v: 0 })
    property var _sLight: ({ x: 0, v: 0 })
    property var _sAimMix: ({ x: 0, v: 0 })

    readonly property real _scaleOriginX: {
        if (!bouncyReveal || interactive) return width * 0.5;
        if (revealEdge === Item.TopLeft || revealEdge === Item.BottomLeft) return 0;
        if (revealEdge === Item.TopRight || revealEdge === Item.BottomRight) return width;
        return width * 0.5;
    }
    readonly property real _scaleOriginY: {
        if (!bouncyReveal || interactive) return height * 0.5;
        if (revealEdge === Item.Top || revealEdge === Item.TopLeft || revealEdge === Item.TopRight) return 0;
        if (revealEdge === Item.Bottom || revealEdge === Item.BottomLeft || revealEdge === Item.BottomRight) return height;
        return height * 0.5;
    }

    transform: [
        Scale {
            id: cardScale
            xScale: root._animScaleX
            yScale: root._animScaleY
            origin.x: root._scaleOriginX
            origin.y: root._scaleOriginY
        },
        Translate {
            id: cardTranslate
            x: root.slideX + root._animTx
            y: root.slideY + root._animTy
        }
    ]

    // Smooth opacity for bouncyReveal cards (separate from spring scale/slide)
    opacity: bouncyReveal ? (revealed ? 1.0 : 0.0) : 1.0
    Behavior on opacity {
        enabled: root.bouncyReveal
        NumberAnimation {
            duration: root.revealed ? 130 : 110
            easing.type: Easing.OutCubic
        }
    }

    Component.onCompleted: {
        _sHoverX = { x: 0, v: 0 };
        _sHoverY = { x: 0, v: 0 };
        _sPress = { x: 0, v: 0 };
        _sPullX = { x: 0, v: 0 };
        _sPullY = { x: 0, v: 0 };
        _sGlow = { x: 0, v: 0 };
        _sGlowSpread = { x: 0, v: 0 };
        _sLight = { x: 0, v: 0 };
        _sAimMix = { x: 0, v: 0 };

        if (bouncyReveal && !revealed) {
            _sOpenX = { x: 0.88, v: 0 };
            _sOpenY = { x: 0.84, v: 0 };
            _sOpenSlide = { x: 1.0, v: 0 };
            _animScaleX = 0.88;
            _animScaleY = 0.84;
            _applyRevealSlide(1.0);
        } else {
            _sOpenX = { x: 1.0, v: 0 };
            _sOpenY = { x: 1.0, v: 0 };
            _sOpenSlide = { x: 0.0, v: 0 };
        }
        _bridgeCardId = GlassBridge.nextCardId();
        _springsInit = true;
        _updateParentOpacity();
        Qt.callLater(updateScreenCoords);
    }

    Component.onDestruction: {
        if (_bridgeCardId > 0 && _bridgeRegisteredNs !== "") {
            GlassBridge.removeCard(_bridgeRegisteredOut, _bridgeRegisteredNs, _bridgeCardId);
        }
    }

    function _applyRevealSlide(t) {
        if (!bouncyReveal) {
            _animTx = _sPullX.x;
            _animTy = _sPullY.x;
            return;
        }
        let rx = 0, ry = 0;
        if (revealEdge === Item.Top) { ry = -12.0 * t; }
        else if (revealEdge === Item.TopLeft) { rx = -4.0 * t; ry = -10.0 * t; }
        else if (revealEdge === Item.TopRight) { rx = 4.0 * t; ry = -10.0 * t; }
        else if (revealEdge === Item.Bottom) { ry = 14.0 * t; }
        _animTx = _sPullX.x + rx;
        _animTy = _sPullY.x + ry;
    }

    function _wakeSprings() {
        if (_springsInit) _springsRunning = true;
    }

    function triggerGlow(localX, localY, intensity) {
        if (!_springsInit || !_pressGlowEnabled || !pressGlow) return;
        const gx = (localX !== undefined ? localX : width * 0.5) - width * 0.5;
        const gy = (localY !== undefined ? localY : height * 0.5) - height * 0.5;
        const str = (intensity !== undefined ? intensity : 1.0) * _pressGlowStrength;
        if (str <= 0.001) return;
        if (_sGlow.x < 0.08) {
            _sGlowSpread.x = 0.0;
            _sGlowSpread.v = 0.0;
        }
        _glowLocalX = gx;
        _glowLocalY = gy;
        _glowLevel = Math.min(Math.max(_sGlow.x, 0.0) + str, 2.8);
        _glowHold = 0.14;
        _wakeSprings();
    }

    function pulse(vx, vy) {
        if (!_springsInit) return;
        const b = _bouncy ? _bounceIntensity : 0.0;
        if (b > 0.01) {
            _sHoverX.v += (vx !== undefined ? vx : 2.2) * b;
            _sHoverY.v += (vy !== undefined ? vy : 2.8) * b;
            _wakeSprings();
        }
    }

    onRevealedChanged: {
        if (!bouncyReveal || !_springsInit) return;
        if (revealed) {
            if (_sOpenX.x > 0.99 && _sOpenY.x > 0.99) {
                _sOpenX.x = 0.88;
                _sOpenY.x = 0.84;
                _sOpenSlide.x = 1.0;
            }
            triggerGlow(width * 0.5, height * 0.5, 0.42);
        }
        _wakeSprings();
    }

    FrameAnimation {
        id: springFrame
        running: root._springsRunning
        onTriggered: {
            const dt = frameTime > 0 ? frameTime : 0.016;
            const b = root._bouncy ? root._bounceIntensity : 0.0;
            let moving = false;

            // 1. Interactive hover droplet wobble & press swell
            const hovTarget = (root.interactive && root._hovered) ? 1.0 : 0.0;
            const prsTarget = (root.interactive && root._pressed) ? 1.0 : 0.0;
            const spHX = GlassPhysics.hoverX(b);
            const spHY = GlassPhysics.hoverY(b);
            const spPr = GlassPhysics.press(b);
            if (GlassPhysics.stepSpring(root._sHoverX, hovTarget, spHX.omega, spHX.zeta, dt)) moving = true;
            if (GlassPhysics.stepSpring(root._sHoverY, hovTarget, spHY.omega, spHY.zeta, dt)) moving = true;
            if (GlassPhysics.stepSpring(root._sPress, prsTarget, spPr.omega, spPr.zeta, dt)) moving = true;

            // 2. Elastic gel pull (bilalgursen PULL)
            let pullTx = 0.0, pullTy = 0.0;
            const size = Math.max(root.width, root.height, 1.0);
            const isSmall = size <= 72.0;
            if (root.pullable && root._pullEnabled && root._pressed) {
                const dx = root._dragNowX - root._pressStartX;
                const dy = root._dragNowY - root._pressStartY;
                const limit = isSmall ? (4.0 + 0.15 * size) : Math.min(10.0, 3.0 + 0.04 * size);
                pullTx = GlassPhysics.rubberBand(dx, limit, 0.55);
                pullTy = GlassPhysics.rubberBand(dy, limit, 0.55);
            }
            const spPull = (root.pullable && root._pullEnabled && root._pressed)
                ? GlassPhysics.pullFollow(size)
                : GlassPhysics.pullRelease(b);
            if (GlassPhysics.stepSpring(root._sPullX, pullTx, spPull.omega, spPull.zeta, dt)) moving = true;
            if (GlassPhysics.stepSpring(root._sPullY, pullTy, spPull.omega, spPull.zeta, dt)) moving = true;

            // 3. Bouncy asymmetric dual-axis reveal
            if (root.bouncyReveal) {
                const tx = root.revealed ? 1.0 : 0.90;
                const ty = root.revealed ? 1.0 : 0.88;
                const ts = root.revealed ? 0.0 : 0.65;
                const spMain = root.revealed ? GlassPhysics.popoverOpenMain(b) : GlassPhysics.popoverClose();
                const spCross = root.revealed ? GlassPhysics.popoverOpenCross(b) : GlassPhysics.popoverClose();
                const spSlide = root.revealed ? GlassPhysics.popoverOpenSlide(b) : GlassPhysics.popoverClose();
                if (GlassPhysics.stepSpring(root._sOpenX, tx, spMain.omega, spMain.zeta, dt)) moving = true;
                if (GlassPhysics.stepSpring(root._sOpenY, ty, spCross.omega, spCross.zeta, dt)) moving = true;
                if (GlassPhysics.stepSpring(root._sOpenSlide, ts, spSlide.omega, spSlide.zeta, dt)) moving = true;
            }

            // 4. Press internal luminance GLOW
            if (root._glowHold > 0.0) {
                root._glowHold = Math.max(0.0, root._glowHold - dt);
                moving = true;
            }
            const glowLit = root._glowHold > 0.0;
            const spG = glowLit ? GlassPhysics.glowRise() : GlassPhysics.glowFade();
            const spGS = GlassPhysics.glowSpread();
            const mg = GlassPhysics.stepSpring(root._sGlow, glowLit ? root._glowLevel : 0.0, spG.omega, spG.zeta, dt);
            const mgs = GlassPhysics.stepSpring(root._sGlowSpread, (glowLit || root._sGlow.x > 0.004) ? 1.0 : 0.0, spGS.omega, spGS.zeta, dt);
            if (mg || (mgs && root._sGlow.x > 0.004)) moving = true;
            root._glowAmount = Math.max(0.0, root._sGlow.x) * 2.4;
            const baseR = Math.max(36.0, Math.min(root.width, root.height) * 1.15);
            root._glowRadiusPx = baseR * (0.85 + 1.45 * GlassPhysics.clamp(root._sGlowSpread.x, 0.0, 1.0));

            // 5. Held press white LIGHT
            const lightTarget = (root.pressGlow && root._pressGlowEnabled && root._pressed) ? 1.0 : 0.0;
            const spL = lightTarget > 0.5 ? GlassPhysics.lightRise() : GlassPhysics.lightFade();
            if (GlassPhysics.stepSpring(root._sLight, lightTarget, spL.omega, spL.zeta, dt)) moving = true;
            root._lightStrength = GlassPhysics.clamp(root._sLight.x, 0.0, 1.2) * root._pressLightStrength;
            root._lightRadiusPx = GlassPhysics.clamp(0.9 * Math.max(root.width, root.height), 48.0, 180.0);

            // 6. Pointer aim blend
            const aimTarget = (root._hovered && root._pointerFollow > 0.001) ? 1.0 : 0.0;
            if (GlassPhysics.stepSpring(root._sAimMix, aimTarget, 10.0, 1.0, dt)) moving = true;
            root._aimMix = GlassPhysics.clamp(root._sAimMix.x, 0.0, 1.0);

            // Combine transforms
            const maxGrowX = Math.min(0.055, 6.0 / Math.max(root.width, 24.0));
            const maxGrowY = Math.min(0.065, 6.0 / Math.max(root.height, 24.0));
            const hxScale = 1.0 + root._sHoverX.x * maxGrowX + root._sPress.x * Math.min(0.035, 4.0 / Math.max(root.width, 24.0));
            const hyScale = 1.0 + root._sHoverY.x * maxGrowY + root._sPress.x * Math.min(0.035, 4.0 / Math.max(root.height, 24.0));

            const mostStretch = isSmall ? 0.18 : 0.10;
            const kx = Math.min(mostStretch, (0.5 * Math.abs(root._sPullX.x)) / Math.max(root.width, 1.0) + 7e-5 * Math.abs(root._sPullX.v));
            const ky = Math.min(mostStretch, (0.5 * Math.abs(root._sPullY.x)) / Math.max(root.height, 1.0) + 7e-5 * Math.abs(root._sPullY.v));
            const psx = (1.0 + kx) / Math.sqrt(1.0 + ky);
            const psy = (1.0 + ky) / Math.sqrt(1.0 + kx);

            const nextSX = hxScale * psx * root._sOpenX.x;
            const nextSY = hyScale * psy * root._sOpenY.x;
            const prevSX = root._animScaleX;
            const prevSY = root._animScaleY;
            const prevTx = root._animTx;
            const prevTy = root._animTy;

            root._animScaleX = nextSX;
            root._animScaleY = nextSY;
            root._applyRevealSlide(root._sOpenSlide.x);

            if (Math.abs(nextSX - prevSX) > 1e-4 || Math.abs(nextSY - prevSY) > 1e-4 ||
                Math.abs(root._animTx - prevTx) > 0.05 || Math.abs(root._animTy - prevTy) > 0.05) {
                root.updateScreenCoords();
            }

            if (!moving) {
                root._springsRunning = false;
            }
        }
    }

    // Passive ancestor pointer observers attached directly to GlassCard (never a higher-z sibling
    // overlay, which would block hover delivery and stick child MouseArea.containsMouse after clicks).
    HoverHandler {
        id: pointerHover
        enabled: root._isRendered && (root.useShader || root.useCompositorGlass)
        blocking: false
        onEnabledChanged: {
            if (!enabled) {
                root._hovered = false;
                root._wakeSprings();
            }
        }
        onHoveredChanged: {
            root._hovered = hovered;
            if (hovered) {
                root._pointerX = point.position.x;
                root._pointerY = point.position.y;
            }
            root._wakeSprings();
        }
        onPointChanged: {
            if (hovered) {
                root._pointerX = point.position.x;
                root._pointerY = point.position.y;
            }
        }
    }

    PointHandler {
        id: passivePress
        enabled: root._isRendered && (root.useShader || root.useCompositorGlass)
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.TakeOverForbidden
        onEnabledChanged: {
            if (!enabled) {
                root._pressed = false;
                root._wakeSprings();
            }
        }
        onCanceled: {
            root._pressed = false;
            root._wakeSprings();
        }
        onActiveChanged: {
            root._pressed = active;
            if (active) {
                root._pressStartX = point.position.x;
                root._pressStartY = point.position.y;
                root._dragNowX = point.position.x;
                root._dragNowY = point.position.y;
                root._lightLocalX = point.position.x - root.width * 0.5;
                root._lightLocalY = point.position.y - root.height * 0.5;
                if (root.pressGlow && root._pressGlowEnabled) {
                    root.triggerGlow(point.position.x, point.position.y, root.interactive ? 1.0 : 0.45);
                }
            }
            root._wakeSprings();
        }
        onPointChanged: {
            if (active && root.pullable && root._pullEnabled) {
                root._dragNowX = point.position.x;
                root._dragNowY = point.position.y;
                root._wakeSprings();
            }
        }
    }

    // Light direction in Qt Y-down local coordinates:
    // - Pointer vector when hovered
    // - Celestial screen-space sun/moon vector when timeOfDayEnabled
    // - Studio top-left (-0.55, -0.83) fallback
    readonly property vector2d _lightDir: {
        if (_aimMix > 0.01) {
            const dx = _pointerX - width * 0.5;
            const dy = _pointerY - height * 0.5;
            const len = Math.hypot(dx, dy);
            if (len > 0.5) return Qt.vector2d(dx / len, dy / len);
        }
        if (_timeOfDayEnabled) {
            const dx = (GlassConfig.lightPos1.x - _centerUvX) * (_scrW / Math.max(1, _scrH));
            const dy = (GlassConfig.lightPos1.y - _centerUvY);
            const len = Math.hypot(dx, dy);
            if (len > 1e-3) return Qt.vector2d(dx / len, dy / len);
        }
        return Qt.vector2d(-0.55, -0.835);
    }

    readonly property real _effectiveFollow: (_aimMix > 0.01)
        ? (_aimMix * _pointerFollow)
        : (_timeOfDayEnabled ? 0.55 : 0.0)

    readonly property vector2d _effectiveShadowOffset: (_isRendered && _timeOfDayEnabled && _timeOfDayDynamicShadow && !barMode)
        ? GlassConfig.computeDynamicShadow(
              _shadowOffsetY,
              _centerUvX,
              _centerUvY,
              _scrW / Math.max(1, _scrH),
              GlassConfig.lightPos1,
              GlassConfig.lightPos2
          )
        : Qt.vector2d(0, _shadowOffsetY)

    readonly property real _effectiveOpacity: root.visible ? (root.opacity * root._parentOpacityMul) : 0.0

    // Declarative card descriptor synced reactively to Wayfire's mg-glass plugin (dirty-only, zero idle CPU)
    readonly property var compositorCardPayload: {
        if (!root.useCompositorGlass || root._bridgeCardId <= 0 || root._effectiveOpacity <= 0.001 ||
            root._cardRectW < 1.0 || root._cardRectH < 1.0) {
            return null;
        }
        const scaleMin = Math.max(0.1, Math.min(root._animScaleX, root._animScaleY));
        return {
            id: root._bridgeCardId,
            x: root._cardRectX,
            y: root._cardRectY,
            w: root._cardRectW,
            h: root._cardRectH,
            opacity: root._effectiveOpacity,
            radius: root.barMode ? 0.0 : (root.radius * scaleMin),
            squircleSmooth: root._squircleSmooth,
            padPx: root._padPx,
            barMode: root.barMode,
            highQualityFrost: root._highQualityFrost,
            tintColor: [root._tintColor.r, root._tintColor.g, root._tintColor.b, root._tintColor.a],
            modeParams: [root._styleInt, root._darkP, 1.0, root.barMode ? 1.0 : 0.0],
            faceTone: [root._effLift, root._effGain, root._effCurve, root._effSaturation],
            faceBend: [root._effBezelPx, root._effPull, root._effDim, root._frostGamma],
            faceLight: [root._shine, root._sheen, root._effHairline, root._hairlineCap],
            frostParams: [root._effBlurSigma, root._effDispersion, root._adaptiveScrim, root._dpr],
            liquidLight: [root._effKitLightMix, root._rimIntensity, root._innerShading, root._topReflection],
            liquidExtra: [root._fresnel, root._caustic, 1.0, root._bezelShine],
            mirrorParams: root._mirrorEnabled
                ? [root._mirrorLine, root._mirrorBand, root._mirrorReach, root._mirrorGain]
                : [0.0, 0.0, 0.0, 0.0],
            aimParams: [root._lightDir.x, root._lightDir.y, root._effectiveFollow, root._step],
            pressGlow: [root._glowLocalX * root._animScaleX, root._glowLocalY * root._animScaleY, root._glowRadiusPx * scaleMin, root._glowAmount],
            pressLight: [root._lightLocalX * root._animScaleX, root._lightLocalY * root._animScaleY, root._lightRadiusPx * scaleMin, root._lightStrength],
            lightTint: [GlassConfig.lightColor1.x, GlassConfig.lightColor1.y, GlassConfig.lightColor1.z, root._timeOfDayEnabled ? root._timeOfDayColorStrength : 0.0],
            accentRim: [Theme.accent.r, Theme.accent.g, Theme.accent.b, root._accentRim],
            shadowParams: root.barMode
                ? [0.0, 0.0, 0.0, 0.0]
                : [root._effectiveShadowOffset.x, root._effectiveShadowOffset.y, Math.max(2.0, root._shadowBlur), GlassPhysics.clamp(root._shadowOpacity, 0.0, 0.85)]
        };
    }

    onCompositorCardPayloadChanged: {
        const outName = root._resolvedOutputName;
        const ns = root._resolvedSurfaceNs;
        if (_bridgeRegisteredNs !== "" && (_bridgeRegisteredNs !== ns || _bridgeRegisteredOut !== outName)) {
            GlassBridge.removeCard(_bridgeRegisteredOut, _bridgeRegisteredNs, _bridgeCardId);
            _bridgeRegisteredOut = "";
            _bridgeRegisteredNs = "";
        }
        if (compositorCardPayload !== null && ns !== "") {
            _bridgeRegisteredOut = outName;
            _bridgeRegisteredNs = ns;
            GlassBridge.upsertCard(outName, ns, _bridgeCardId, compositorCardPayload);
        } else if (_bridgeRegisteredNs !== "") {
            GlassBridge.removeCard(_bridgeRegisteredOut, _bridgeRegisteredNs, _bridgeCardId);
            _bridgeRegisteredOut = "";
            _bridgeRegisteredNs = "";
        }
    }

    onUseCompositorGlassChanged: {
        if (useCompositorGlass && root.visible) {
            Qt.callLater(updateScreenCoords);
        }
    }

    // Exterior analytical drop shadow (rendered by mg-glass when compositor glass is active)
    RectangularShadow {
        visible: root.useShader && !root.barMode && root._shadowOpacity > 0.005
        z: -2
        anchors.fill: parent
        radius: root.radius
        blur: Math.max(2, root._shadowBlur)
        offset: root._effectiveShadowOffset
        color: Qt.rgba(0.0, 0.0, 0.0, GlassPhysics.clamp(root._shadowOpacity, 0.0, 0.85))
    }

    // Qt 6 bilalgursen/liquid-glass ShaderEffect (padded outward by _padPx for crisp exterior hairline & glow halo)
    ShaderEffect {
        id: glassShader
        visible: root.useShader
        z: -1
        anchors.fill: parent
        anchors.margins: -root._padPx
        blending: true

        readonly property variant bgTex: root.backdrop ? root.backdrop.sharpSource : null
        readonly property variant blurredBgTex: root.backdrop ? root.backdrop.blurredSource : null

        readonly property real cornerRadius: root.radius
        readonly property real squircleSmooth: root._squircleSmooth
        readonly property real padPx: root._padPx

        readonly property size itemSize: Qt.size(Math.max(2, root.width), Math.max(2, root.height))
        readonly property size screenSize: Qt.size(root._scrW, root._scrH)

        readonly property vector4d uvRect: Qt.vector4d(root._uvX0, root._uvY0, root._uvX1, root._uvY1)
        // Straight RGBA vector4d (never `property color`, which Qt 6 premultiplies by alpha)
        readonly property vector4d tintColor: Qt.vector4d(
            root._tintColor.r,
            root._tintColor.g,
            root._tintColor.b,
            root._tintColor.a
        )

        readonly property vector4d modeParams: Qt.vector4d(
            root._styleInt,
            root._darkP,
            (root.backdrop && root.backdrop.ready) ? (root._highQualityFrost ? 2.0 : 1.0) : 0.0,
            root.barMode
                ? ((root.backdrop && root.backdrop.cropHeight > 0 && !root.backdrop.useScreencopy) ? root.backdrop.captureH : 1.0)
                : 0.0
        )
        readonly property vector4d faceTone: Qt.vector4d(
            root._effLift,
            root._effGain,
            root._effCurve,
            root._effSaturation
        )
        readonly property vector4d faceBend: Qt.vector4d(
            root._effBezelPx,
            root._effPull,
            root._effDim,
            root._frostGamma
        )
        readonly property vector4d faceLight: Qt.vector4d(
            root._shine,
            root._sheen,
            root._effHairline,
            root._hairlineCap
        )
        readonly property vector4d frostParams: Qt.vector4d(
            root._effBlurSigma,
            root._effDispersion,
            root._adaptiveScrim,
            root._dpr
        )
        readonly property vector4d liquidLight: Qt.vector4d(
            root._effKitLightMix,
            root._rimIntensity,
            root._innerShading,
            root._topReflection
        )
        readonly property vector4d liquidExtra: Qt.vector4d(
            root._fresnel,
            root._caustic,
            1.0,
            root._bezelShine
        )
        readonly property vector4d mirrorParams: Qt.vector4d(
            root._mirrorEnabled ? root._mirrorLine : 0.0,
            root._mirrorEnabled ? root._mirrorBand : 0.0,
            root._mirrorEnabled ? root._mirrorReach : 0.0,
            root._mirrorEnabled ? root._mirrorGain : 0.0
        )
        readonly property vector4d aimParams: Qt.vector4d(
            root._lightDir.x,
            root._lightDir.y,
            root._effectiveFollow,
            root._step
        )
        readonly property vector4d pressGlow: Qt.vector4d(
            root._glowLocalX,
            root._glowLocalY,
            root._glowRadiusPx,
            root._glowAmount
        )
        readonly property vector4d pressLight: Qt.vector4d(
            root._lightLocalX,
            root._lightLocalY,
            root._lightRadiusPx,
            root._lightStrength
        )
        readonly property vector4d lightTint: Qt.vector4d(
            GlassConfig.lightColor1.x,
            GlassConfig.lightColor1.y,
            GlassConfig.lightColor1.z,
            root._timeOfDayEnabled ? root._timeOfDayColorStrength : 0.0
        )
        readonly property vector4d accentRim: Qt.vector4d(
            Theme.accent.r,
            Theme.accent.g,
            Theme.accent.b,
            root._accentRim
        )

        fragmentShader: Qt.resolvedUrl("../shaders/liquid_glass.frag.qsb")
    }

    // Classic translucent frosted fallback (when Liquid Glass is toggled off or before backdrop initializes)
    Rectangle {
        visible: !root.useShader && !root.useCompositorGlass
        z: -1
        anchors.fill: parent
        color: root.color
        radius: root.barMode ? 0 : root.radius
        border.width: root.barMode ? 0 : 1
        border.color: Theme.glassBorder

        Rectangle {
            visible: root.showSpecular && !root.barMode
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(0, parent.width - root.radius * 1.4)
            height: 1
            radius: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.25; color: Qt.rgba(Theme.specularTop.r, Theme.specularTop.g, Theme.specularTop.b, Theme.specularTop.a * 0.75) }
                GradientStop { position: 0.50; color: Theme.specularTop }
                GradientStop { position: 0.75; color: Qt.rgba(Theme.specularTop.r, Theme.specularTop.g, Theme.specularTop.b, Theme.specularTop.a * 0.75) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }
}
