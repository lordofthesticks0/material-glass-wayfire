import QtQuick
import QtQuick.Window
import QtQuick.Effects
import "../services"

Item {
    id: root

    property bool elevated: false
    property bool widgetSurface: false
    property real borderAlpha: 0.22
    property bool showSpecular: true
    property real radius: Theme.radiusLg
    property color color: widgetSurface ? Theme.glassWidgetBg : (elevated ? Theme.glassElevated : Theme.glassBg)

    // Liquid Glass surface controls (all cards adhere to global Dark/Light GlassConfig profiles)
    property var backdrop: null
    property bool liquidGlass: ShellState.liquidGlassEnabled
    property bool barMode: false
    property real windowOffsetX: 0
    property real windowOffsetY: 0

    // Live-bound Liquid Glass Studio parameters from GlassConfig (~/.config/material-glass/liquid-glass.json),
    // smoothly blended between independent global Dark and Light mode profiles via Theme.lightProgress.
    readonly property int _cfgRev: GlassConfig.revision
    readonly property real _lp: Theme.lightProgress
    readonly property string _activeMode: Theme.effectiveMode

    function _blendNum(key, fallback) {
        const d = GlassConfig.valForMode("dark", key, fallback);
        const l = GlassConfig.valForMode("light", key, fallback);
        return d + (l - d) * _lp;
    }

    function _modeBool(key, fallback) {
        return !!GlassConfig.valForMode(_activeMode, key, fallback);
    }

    readonly property real _shapeSmoothing: (_cfgRev >= 0) ? _blendNum("shapeSmoothing", 100) : 100
    readonly property real _refThickness: (_cfgRev >= 0) ? _blendNum("refThickness", 24) : 24
    readonly property real _refDistance: (_cfgRev >= 0) ? _blendNum("refDistance", 0.055) : 0.055
    readonly property real _refFactor: (_cfgRev >= 0) ? _blendNum("refFactor", 1.45) : 1.45
    readonly property real _refDispersion: (_cfgRev >= 0) ? _blendNum("refDispersion", 8) : 8

    // Automatically cap bezel refraction thickness to 38% of the narrowest surface dimension
    // (or bar height in barMode) and scale refraction distance proportionally so thin surfaces
    // (34px TopBar, 54px OSD, 58px Dock) stay crisp under large global refThickness values.
    readonly property real _bezelLimitDim: barMode ? Math.max(2, height) : Math.max(2, Math.min(width, height))
    readonly property real _effectiveRefThickness: Math.min(_refThickness, Math.max(4.0, _bezelLimitDim * 0.38))
    readonly property real _bezelScale: (_refThickness > 0.5) ? (_effectiveRefThickness / _refThickness) : 1.0
    readonly property real _effectiveRefDistance: _refDistance * _bezelScale
    readonly property real _rimRangeScale: Math.sqrt(Math.max(0.55, Math.min(1.0, _bezelLimitDim / 110.0)))

    readonly property color _darkBaseTint: (_cfgRev >= 0) ? GlassConfig.tintForMode("dark") : Qt.rgba(0.06, 0.08, 0.13, 0.14)
    readonly property color _lightBaseTint: (_cfgRev >= 0) ? GlassConfig.tintForMode("light") : Qt.rgba(0.98, 0.98, 0.99, 0.68)
    readonly property real _darkTintR: _darkBaseTint.r * 0.45 + Theme.m3SurfaceContainer.r * 0.55
    readonly property real _darkTintG: _darkBaseTint.g * 0.45 + Theme.m3SurfaceContainer.g * 0.55
    readonly property real _darkTintB: _darkBaseTint.b * 0.45 + Theme.m3SurfaceContainer.b * 0.55
    readonly property real _lightTintR: _lightBaseTint.r * 0.45 + Theme.m3SurfaceContainer.r * 0.55
    readonly property real _lightTintG: _lightBaseTint.g * 0.45 + Theme.m3SurfaceContainer.g * 0.55
    readonly property real _lightTintB: _lightBaseTint.b * 0.45 + Theme.m3SurfaceContainer.b * 0.55
    readonly property color _tintColor: Qt.rgba(
        _darkTintR * (1.0 - _lp) + _lightTintR * _lp,
        _darkTintG * (1.0 - _lp) + _lightTintG * _lp,
        _darkTintB * (1.0 - _lp) + _lightTintB * _lp,
        _darkBaseTint.a * (1.0 - _lp) + _lightBaseTint.a * _lp
    )
    readonly property real _adaptiveScrim: (_cfgRev >= 0) ? _blendNum("adaptiveScrim", 0.18) : 0.18
    readonly property real _blurRadius: (_cfgRev >= 0) ? _blendNum("blurRadius", 18) : 18
    readonly property bool _blurEdge: (_cfgRev >= 0) ? _modeBool("blurEdge", true) : true

    readonly property real _glareAngle: (_cfgRev >= 0) ? _blendNum("glareAngle", -45) : -45
    readonly property real _glareFactor: (_cfgRev >= 0) ? _blendNum("glareFactor", 90) : 90
    readonly property real _glareRange: (_cfgRev >= 0) ? _blendNum("glareRange", 32) : 32
    readonly property real _glareHardness: (_cfgRev >= 0) ? _blendNum("glareHardness", 20) : 20
    readonly property real _glareConvergence: (_cfgRev >= 0) ? _blendNum("glareConvergence", 50) : 50
    readonly property real _glareOppositeFactor: (_cfgRev >= 0) ? _blendNum("glareOppositeFactor", 80) : 80
    readonly property bool _timeOfDayEnabled: (_cfgRev >= 0) ? _modeBool("timeOfDayEnabled", true) : true
    readonly property real _timeOfDayColorStrength: (_cfgRev >= 0) ? _blendNum("timeOfDayColorStrength", 0.55) : 0.55
    readonly property bool _timeOfDayDynamicShadow: (_cfgRev >= 0) ? _modeBool("timeOfDayDynamicShadow", true) : true

    readonly property bool _envRimEnabled: (_cfgRev >= 0) ? _modeBool("envRimEnabled", true) : true
    readonly property real _envRimStrength: (_cfgRev >= 0) ? _blendNum("envRimStrength", 0.45) : 0.45
    readonly property real _envRimSampleRadius: (_cfgRev >= 0) ? _blendNum("envRimSampleRadius", 28) : 28
    readonly property real _envRimSaturation: (_cfgRev >= 0) ? _blendNum("envRimSaturation", 1.35) : 1.35

    readonly property bool _hemiEnabled: (_cfgRev >= 0) ? _modeBool("hemiEnabled", true) : true
    readonly property real _hemiSkyStrength: (_cfgRev >= 0) ? _blendNum("hemiSkyStrength", 0.28) : 0.28
    readonly property real _hemiGroundDarken: (_cfgRev >= 0) ? _blendNum("hemiGroundDarken", 0.16) : 0.16
    readonly property real _hemiAccentRimStrength: (_cfgRev >= 0) ? _blendNum("hemiAccentRimStrength", 0.24) : 0.24

    readonly property bool _pointerEnabled: (_cfgRev >= 0) ? _modeBool("pointerEnabled", true) : true
    readonly property real _pointerStrength: (_cfgRev >= 0) ? _blendNum("pointerStrength", 0.45) : 0.45
    readonly property real _pointerRadius: (_cfgRev >= 0) ? _blendNum("pointerRadius", 180) : 180
    readonly property real _pointerSurfaceBloom: (_cfgRev >= 0) ? _blendNum("pointerSurfaceBloom", 0.14) : 0.14

    readonly property real _refFresnelFactor: (_cfgRev >= 0) ? _blendNum("refFresnelFactor", 24) : 24
    readonly property real _refFresnelRange: (_cfgRev >= 0) ? _blendNum("refFresnelRange", 32) : 32
    readonly property real _refFresnelHardness: (_cfgRev >= 0) ? _blendNum("refFresnelHardness", 20) : 20

    readonly property real _darkEdgeFactor: (_cfgRev >= 0) ? _blendNum("darkEdgeFactor", 60) : 60
    readonly property real _darkEdgeWidth: (_cfgRev >= 0) ? _blendNum("darkEdgeWidth", 1.5) : 1.5
    readonly property real _darkEdgeRange: (_cfgRev >= 0) ? _blendNum("darkEdgeRange", 75) : 75
    readonly property real _darkEdgeFade: (_cfgRev >= 0) ? _blendNum("darkEdgeFade", 67) : 67
    readonly property real _darkEdgeSoftness: (_cfgRev >= 0) ? _blendNum("darkEdgeSoftness", 0.3) : 0.3
    readonly property real _darkEdgeLighting: (_cfgRev >= 0) ? _blendNum("darkEdgeLighting", 25) : 25

    readonly property real _shadowFactor: (_cfgRev >= 0) ? _blendNum("shadowFactor", 35) : 35
    readonly property real _shadowExpand: (_cfgRev >= 0) ? _blendNum("shadowExpand", 26) : 26
    readonly property vector2d _darkShadowPos: (_cfgRev >= 0) ? GlassConfig.shadowPosForMode("dark") : Qt.vector2d(0, -10)
    readonly property vector2d _lightShadowPos: (_cfgRev >= 0) ? GlassConfig.shadowPosForMode("light") : Qt.vector2d(0, -10)
    readonly property vector2d _shadowPosition: Qt.vector2d(
        _darkShadowPos.x * (1.0 - _lp) + _lightShadowPos.x * _lp,
        _darkShadowPos.y * (1.0 - _lp) + _lightShadowPos.y * _lp
    )

    readonly property int _step: (_cfgRev >= 0) ? GlassConfig.valForMode(_activeMode, "step", 9) : 9

    readonly property bool _isRendered: root.visible && root.opacity > 0.001
    readonly property bool useShader: liquidGlass && backdrop !== null && backdrop.ready

    // Precompute Apple G2 continuous corner cubic parameters whenever geometry or smoothing changes
    readonly property var _smoothCorners: barMode
        ? ({ horizontal: Qt.vector4d(0, 0, 0, 0), vertical: Qt.vector4d(0, 0, 0, 0) })
        : GlassConfig.buildSmoothCorners(Math.max(2, width), Math.max(2, height), radius, _shapeSmoothing)

    // Track logical screen position for pixel-accurate refraction UVs
    property real _mappedX: 0
    property real _mappedY: 0

    function updateScreenCoords() {
        if (!root.visible) return;
        const pt = root.mapToItem(null, 0, 0);
        if (pt) {
            _mappedX = pt.x + windowOffsetX;
            _mappedY = pt.y + windowOffsetY;
        }
    }

    onXChanged: updateScreenCoords()
    onYChanged: updateScreenCoords()
    onWidthChanged: updateScreenCoords()
    onHeightChanged: updateScreenCoords()
    onScaleChanged: updateScreenCoords()
    onWindowOffsetXChanged: updateScreenCoords()
    onWindowOffsetYChanged: updateScreenCoords()
    onVisibleChanged: if (visible) Qt.callLater(updateScreenCoords)
    Component.onCompleted: Qt.callLater(updateScreenCoords)

    // Re-sync screen UV coordinates when ancestor layouts or Wayland layer windows configure/resize
    Connections {
        target: root.parent
        ignoreUnknownSignals: true
        function onXChanged() { root.updateScreenCoords() }
        function onYChanged() { root.updateScreenCoords() }
        function onWidthChanged() { root.updateScreenCoords() }
        function onHeightChanged() { root.updateScreenCoords() }
    }

    Connections {
        target: root.parent ? root.parent.parent : null
        ignoreUnknownSignals: true
        function onXChanged() { root.updateScreenCoords() }
        function onYChanged() { root.updateScreenCoords() }
        function onWidthChanged() { root.updateScreenCoords() }
        function onHeightChanged() { root.updateScreenCoords() }
    }

    Connections {
        target: root.Window.window
        ignoreUnknownSignals: true
        function onWidthChanged() { Qt.callLater(root.updateScreenCoords) }
        function onHeightChanged() { Qt.callLater(root.updateScreenCoords) }
    }

    readonly property real _scrW: (backdrop && backdrop.screenW > 0) ? backdrop.screenW : 1536
    readonly property real _scrH: (backdrop && backdrop.screenH > 0) ? backdrop.screenH : 864
    readonly property real _dpr: Math.max(1.0, Screen.devicePixelRatio || 1.0)

    readonly property vector2d _effectiveShadowPosition: (_isRendered && _timeOfDayEnabled && _timeOfDayDynamicShadow && !barMode)
        ? GlassConfig.computeDynamicShadow(
              _shadowPosition,
              (_mappedX + width * 0.5) / _scrW,
              (_mappedY + height * 0.5) / _scrH,
              _scrW / _scrH,
              GlassConfig.lightPos1,
              GlassConfig.lightPos2
          )
        : _shadowPosition

    // Passive pointer tracking for localized specular sheen (never blocks child MouseAreas/controls)
    property real _pointerX: width * 0.5
    property real _pointerY: height * 0.5
    readonly property bool _pointerActive: _isRendered && useShader && _pointerEnabled && pointerHover.hovered
    property real _pointerAlpha: _pointerActive ? 1.0 : 0.0
    Behavior on _pointerAlpha {
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }

    HoverHandler {
        id: pointerHover
        enabled: root._isRendered && root.useShader && root._pointerEnabled
        blocking: false
        onHoveredChanged: {
            if (hovered) {
                root._pointerX = point.position.x;
                root._pointerY = point.position.y;
            }
        }
        onPointChanged: {
            if (hovered) {
                root._pointerX = point.position.x;
                root._pointerY = point.position.y;
            }
        }
    }

    // Analytical exterior drop shadow driven by liquid-glass-studio shadow parameters
    RectangularShadow {
        visible: root.useShader && !root.barMode && root._shadowFactor > 0.01
        z: -2
        anchors.fill: parent
        radius: root.radius
        blur: Math.max(2, root._shadowExpand)
        // liquid-glass-studio uses WebGL Y-up (negative Y = downward shadow)
        offset: Qt.vector2d(root._effectiveShadowPosition.x, -root._effectiveShadowPosition.y)
        color: Qt.rgba(0.0, 0.0, 0.0, Math.max(0.0, Math.min(0.85, (root._shadowFactor / 100.0) * 0.95)))
    }

    // Real Qt6 Liquid Glass Studio ShaderEffect
    ShaderEffect {
        id: glassShader
        visible: root.useShader
        z: -1
        anchors.fill: parent
        blending: true

        readonly property variant bgTex: root.backdrop ? root.backdrop.sharpSource : null
        readonly property variant blurredBgTex: root.backdrop ? root.backdrop.blurredSource : null

        readonly property real cornerRadius: root.radius
        readonly property real refThickness: root._effectiveRefThickness
        readonly property real refDistance: root._effectiveRefDistance

        readonly property size itemSize: Qt.size(Math.max(2, root.width), Math.max(2, root.height))
        readonly property size screenSize: Qt.size(root._scrW, root._scrH)

        readonly property vector4d uvRect: Qt.vector4d(
            root._mappedX / root._scrW,
            root._mappedY / root._scrH,
            (root._mappedX + root.width) / root._scrW,
            (root._mappedY + root.height) / root._scrH
        )
        // IMPORTANT: pass as vector4d (straight RGBA), NOT `property color` — Qt 6 ShaderEffect
        // premultiplies `property color` uniforms by alpha, which turned light white tints into dark grey!
        readonly property vector4d tintColor: Qt.vector4d(
            root._tintColor.r,
            root._tintColor.g,
            root._tintColor.b,
            root._tintColor.a
        )
        readonly property vector4d cornerHorizontal: root._smoothCorners.horizontal
        readonly property vector4d cornerVertical: root._smoothCorners.vertical

        readonly property real refFactor: root._refFactor
        readonly property real refDispersion: root._refDispersion
        readonly property real blurRadius: root._blurRadius
        readonly property real blurEdge: root._blurEdge ? 1.0 : 0.0

        readonly property real fresnelRange: root._refFresnelRange * root._rimRangeScale
        readonly property real fresnelHardness: root._refFresnelHardness / 100.0
        readonly property real fresnelFactor: root._refFresnelFactor / 100.0
        readonly property real glareRange: root._glareRange * root._rimRangeScale

        readonly property real glareHardness: root._glareHardness / 100.0
        readonly property real glareFactor: root._glareFactor / 100.0
        readonly property real glareConvergence: root._glareConvergence / 100.0
        readonly property real glareOppositeFactor: root._glareOppositeFactor / 100.0

        readonly property real glareAngleRad: (root._glareAngle * Math.PI) / 180.0
        readonly property real darkEdgeWidth: root._darkEdgeWidth
        readonly property real darkEdgeFactor: root._darkEdgeFactor / 100.0
        readonly property real darkEdgeSoftness: root._darkEdgeSoftness

        readonly property real darkEdgeFade: root._darkEdgeFade / 100.0
        readonly property real darkEdgeRange: root._darkEdgeRange / 100.0
        readonly property real darkEdgeLighting: root._darkEdgeLighting / 100.0
        readonly property real adaptiveScrim: root._adaptiveScrim

        readonly property vector2d shadowPosition: root._effectiveShadowPosition
        readonly property real shadowFactor: root._shadowFactor / 100.0
        readonly property real shadowExpand: root._shadowExpand

        readonly property real hasBackdrop: (root.backdrop && root.backdrop.ready) ? 1.0 : 0.0
        readonly property real barMode: root.barMode
            ? ((root.backdrop && root.backdrop.cropHeight > 0 && !root.backdrop.useScreencopy) ? root.backdrop.captureH : 1.0)
            : 0.0
        readonly property real stepMode: root._step
        readonly property real dpr: root._dpr

        readonly property vector4d lightPos1: GlassConfig.lightPos1
        readonly property vector4d lightPos2: GlassConfig.lightPos2
        readonly property vector4d lightColor1: Qt.vector4d(
            GlassConfig.lightColor1.x,
            GlassConfig.lightColor1.y,
            GlassConfig.lightColor1.z,
            root._timeOfDayColorStrength
        )
        readonly property vector4d lightColor2: Qt.vector4d(
            GlassConfig.lightColor2.x,
            GlassConfig.lightColor2.y,
            GlassConfig.lightColor2.z,
            root._timeOfDayEnabled ? 1.0 : 0.0
        )

        readonly property vector4d envRimParams: Qt.vector4d(
            root._envRimEnabled ? 1.0 : 0.0,
            root._envRimStrength,
            root._envRimSampleRadius,
            root._envRimSaturation
        )
        readonly property vector4d hemiParams: Qt.vector4d(
            root._hemiEnabled ? 1.0 : 0.0,
            root._hemiSkyStrength,
            root._hemiGroundDarken,
            root._hemiAccentRimStrength
        )
        readonly property vector4d accentColor: Qt.vector4d(
            Theme.accent.r,
            Theme.accent.g,
            Theme.accent.b,
            root._pointerSurfaceBloom
        )
        readonly property vector4d pointerState: Qt.vector4d(
            root._pointerX,
            root._pointerY,
            root._pointerEnabled ? (root._pointerAlpha * root._pointerStrength) : 0.0,
            root._pointerRadius
        )

        fragmentShader: Qt.resolvedUrl("../shaders/liquid_glass.frag.qsb")
    }

    // Classic translucent frosted fallback (when Liquid Glass is toggled off or before backdrop initializes)
    Rectangle {
        visible: !root.useShader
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
