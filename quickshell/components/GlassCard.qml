import QtQuick
import "../services"

Item {
    id: root

    property bool elevated: false
    property bool widgetSurface: false
    property real borderAlpha: 0.22
    property bool showSpecular: true
    property real radius: Theme.radiusLg
    property color color: widgetSurface ? Theme.glassWidgetBg : (elevated ? Theme.glassElevated : Theme.glassBg)

    // Liquid Glass optical parameters (ported from liquid-glass-canvas)
    property var backdrop: null
    property bool liquidGlass: ShellState.liquidGlassEnabled
    property bool barMode: false
    property real windowOffsetX: 0
    property real windowOffsetY: 0
    property real refThickness: barMode ? 12.0 : (widgetSurface ? 20.0 : (elevated ? 22.0 : 18.0))
    property real refFactor: 1.48
    property real refDistance: barMode ? 0.018 : 0.036
    property real refDispersion: barMode ? 4.0 : 8.5
    property real shapeRoundness: 4.5
    property real fresnelRange: 28.0
    property real fresnelHardness: 0.18
    property real fresnelFactor: barMode ? 0.14 : 0.26
    property real glareRange: 26.0
    property real glareHardness: 0.18
    property real glareFactor: barMode ? 0.22 : 0.72
    property real glareConvergence: 0.55
    property real glareOppositeFactor: 0.72
    property real glareAngleRad: -0.785398
    property real edgeClarity: barMode ? 0.35 : 0.70

    readonly property bool useShader: liquidGlass && backdrop !== null && backdrop.ready

    // Track logical screen position for pixel-accurate refraction UVs
    property real _mappedX: 0
    property real _mappedY: 0

    function updateScreenCoords() {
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
    onWindowOffsetXChanged: updateScreenCoords()
    onWindowOffsetYChanged: updateScreenCoords()
    onVisibleChanged: if (visible) updateScreenCoords()
    Component.onCompleted: Qt.callLater(updateScreenCoords)

    readonly property real _scrW: (backdrop && backdrop.screenW > 0) ? backdrop.screenW : 1536
    readonly property real _scrH: (backdrop && backdrop.screenH > 0) ? backdrop.screenH : 864

    // Real Qt6 Liquid Glass ShaderEffect
    ShaderEffect {
        id: glassShader
        visible: root.useShader
        z: -1
        anchors.fill: parent
        blending: true

        readonly property variant bgTex: root.backdrop ? root.backdrop.sharpSource : null
        readonly property variant blurredBgTex: root.backdrop ? root.backdrop.blurredSource : null

        readonly property real cornerRadius: root.radius
        readonly property real shapeRoundness: root.shapeRoundness
        readonly property real refThickness: root.refThickness
        readonly property size itemSize: Qt.size(Math.max(2, root.width), Math.max(2, root.height))
        readonly property size screenSize: Qt.size(root._scrW, root._scrH)
        readonly property vector4d uvRect: Qt.vector4d(
            root._mappedX / root._scrW,
            root._mappedY / root._scrH,
            (root._mappedX + root.width) / root._scrW,
            (root._mappedY + root.height) / root._scrH
        )
        readonly property color tintColor: Qt.rgba(
            root.color.r,
            root.color.g,
            root.color.b,
            root.barMode ? 0.24 : (root.elevated ? 0.26 : (root.widgetSurface ? 0.20 : 0.22))
        )
        readonly property real refFactor: root.refFactor
        readonly property real refDistance: root.refDistance
        readonly property real refDispersion: root.refDispersion
        readonly property real fresnelRange: root.fresnelRange
        readonly property real fresnelHardness: root.fresnelHardness
        readonly property real fresnelFactor: root.fresnelFactor
        readonly property real glareRange: root.glareRange
        readonly property real glareHardness: root.glareHardness
        readonly property real glareFactor: root.glareFactor
        readonly property real glareConvergence: root.glareConvergence
        readonly property real glareOppositeFactor: root.glareOppositeFactor
        readonly property real glareAngleRad: root.glareAngleRad
        readonly property real edgeClarity: root.edgeClarity
        readonly property real borderAlpha: root.borderAlpha
        readonly property real hasBackdrop: (root.backdrop && root.backdrop.ready) ? 1.0 : 0.0
        readonly property real barMode: root.barMode ? 1.0 : 0.0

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
        border.color: Qt.rgba(1, 1, 1, root.borderAlpha)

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
                GradientStop { position: 0.25; color: Qt.rgba(1, 1, 1, 0.22) }
                GradientStop { position: 0.50; color: Qt.rgba(1, 1, 1, 0.34) }
                GradientStop { position: 0.75; color: Qt.rgba(1, 1, 1, 0.22) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }
}
