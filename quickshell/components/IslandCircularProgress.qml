import QtQuick
import QtQuick.Shapes
import "../services"

// Compact circular M3 progress ring matching the 20x20 left glyph footprint.
// Supports spring-eased determinate progress (with completion pop) and rotating indeterminate arc.
Item {
    id: root

    property real value: 0.0          // 0.0 .. 1.0
    property bool indeterminate: false
    property bool active: true
    property int size: 18
    property real strokeWidth: 2.4
    property color trackColor: Qt.rgba(1, 1, 1, 0.14)
    property color fillColor: Theme.m3Primary

    implicitWidth: size
    implicitHeight: size

    property real _displayVal: Math.max(0.0, Math.min(1.0, value))
    property var _valSpring: ({ x: 0.0, v: 0.0 })
    property real _popScale: 1.0
    property var _popSpring: ({ x: 1.0, v: 0.0 })
    property real _spinDeg: -90.0
    property bool _springRunning: false

    Component.onCompleted: {
        const clamped = Math.max(0.0, Math.min(1.0, value));
        _valSpring = { x: clamped, v: 0.0 };
        _displayVal = clamped;
    }

    onValueChanged: {
        const prev = _valSpring.x;
        const clamped = Math.max(0.0, Math.min(1.0, value));
        if (clamped > prev + 0.02 && !indeterminate && active) {
            _popSpring = { x: 1.0, v: 2.2 };
        }
        _springRunning = true;
    }

    FrameAnimation {
        running: root.active && (root._springRunning || root.indeterminate)
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;
            let moving = false;

            if (root.indeterminate) {
                root._spinDeg = (root._spinDeg + dt * 300.0) % 360.0;
            }

            if (root._springRunning) {
                const sp = GlassPhysics.sliderThumb(b);
                const target = Math.max(0.0, Math.min(1.0, root.value));
                if (GlassPhysics.stepSpring(root._valSpring, target, sp.omega, sp.zeta, dt)) {
                    moving = true;
                }
                root._displayVal = Math.max(0.0, Math.min(1.0, root._valSpring.x));

                const pSp = GlassPhysics.dockIcon(b);
                if (GlassPhysics.stepSpring(root._popSpring, 1.0, pSp.omega, pSp.zeta, dt)) {
                    moving = true;
                }
                root._popScale = Math.max(0.7, root._popSpring.x);

                if (!moving) root._springRunning = false;
            }
        }
    }

    readonly property real _cx: width * 0.5
    readonly property real _cy: height * 0.5
    readonly property real _rad: Math.max(3.0, Math.min(width, height) * 0.5 - strokeWidth * 0.5 - 0.5)

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        transform: Scale {
            xScale: root._popScale
            yScale: root._popScale
            origin.x: root._cx
            origin.y: root._cy
        }

        // Background track ring
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.trackColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root._cx
                centerY: root._cy
                radiusX: root._rad
                radiusY: root._rad
                startAngle: -90
                sweepAngle: 360
            }
        }

        // Active sweep arc (determinate or spinning indeterminate)
        ShapePath {
            fillColor: "transparent"
            strokeColor: (root.indeterminate || root._displayVal > 0.005) ? root.fillColor : "transparent"
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root._cx
                centerY: root._cy
                radiusX: root._rad
                radiusY: root._rad
                startAngle: root.indeterminate ? root._spinDeg : -90
                sweepAngle: root.indeterminate ? 115 : Math.max(12, 360 * root._displayVal)
            }
        }
    }
}
