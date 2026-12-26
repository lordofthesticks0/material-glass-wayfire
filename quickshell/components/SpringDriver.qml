import QtQuick
import "../services"

// Zero-idle-CPU analytical damped spring driver for interactive pills, buttons, icons, and sliders.
// Uses out-of-phase X/Y springs (bilalgursen/liquid-glass droplet wobble) and stops its FrameAnimation
// immediately when all springs settle.
QtObject {
    id: root

    property bool hovered: false
    property bool pressed: false
    property real hoverScaleX: 1.04
    property real hoverScaleY: 1.04
    property real pressScaleX: 0.95
    property real pressScaleY: 0.95
    property real restScaleX: 1.0
    property real restScaleY: 1.0
    property real targetY: 0.0
    property bool gelWobble: true

    readonly property real scaleX: _sx
    readonly property real scaleY: _sy
    readonly property real offsetY: _oy

    property real _sx: restScaleX
    property real _sy: restScaleY
    property real _oy: targetY

    property var _sX: ({ x: 1.0, v: 0.0 })
    property var _sY: ({ x: 1.0, v: 0.0 })
    property var _sOff: ({ x: 0.0, v: 0.0 })
    property bool _initialized: false
    property bool _running: false

    Component.onCompleted: {
        _sX = { x: restScaleX, v: 0.0 };
        _sY = { x: restScaleY, v: 0.0 };
        _sOff = { x: targetY, v: 0.0 };
        _sx = restScaleX;
        _sy = restScaleY;
        _oy = targetY;
        _initialized = true;
    }

    function _wake() {
        if (_initialized) _running = true;
    }

    function kick(vx, vy, vyOff) {
        if (!_initialized) return;
        const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;
        if (b <= 0.01) return;
        if (vx !== undefined) _sX.v += vx * b;
        if (vy !== undefined) _sY.v += vy * b;
        if (vyOff !== undefined) _sOff.v += vyOff * b;
        _running = true;
    }

    onHoveredChanged: _wake()
    onPressedChanged: _wake()
    onRestScaleXChanged: _wake()
    onRestScaleYChanged: _wake()
    onTargetYChanged: _wake()

    property FrameAnimation _anim: FrameAnimation {
        running: root._running
        onTriggered: {
            const dt = frameTime > 0 ? frameTime : 0.016;
            const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;

            const tx = root.pressed ? root.pressScaleX : (root.hovered ? root.hoverScaleX : root.restScaleX);
            const ty = root.pressed ? root.pressScaleY : (root.hovered ? root.hoverScaleY : root.restScaleY);

            const spX = root.pressed ? GlassPhysics.press(b) : (root.gelWobble ? GlassPhysics.hoverX(b) : GlassPhysics.dockIcon(b));
            const spY = root.pressed ? GlassPhysics.press(b) : (root.gelWobble ? GlassPhysics.hoverY(b) : GlassPhysics.dockIcon(b));
            const spO = GlassPhysics.dockIcon(b);

            const mx = GlassPhysics.stepSpring(root._sX, tx, spX.omega, spX.zeta, dt);
            const my = GlassPhysics.stepSpring(root._sY, ty, spY.omega, spY.zeta, dt);
            const mo = GlassPhysics.stepSpring(root._sOff, root.targetY, spO.omega, spO.zeta, dt);

            root._sx = root._sX.x;
            root._sy = root._sY.x;
            root._oy = root._sOff.x;

            if (!mx && !my && !mo) {
                root._running = false;
            }
        }
    }
}
