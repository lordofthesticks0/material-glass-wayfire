import QtQuick
import QtQuick.Shapes
import "../services"

// Compact circular M3 progress indicator matching the 20x20 Dynamic Island right slot.
// - No to-do list (indeterminate): hides the circle and shows a larger breathing dot while working
//   (or a calm steady dot when waiting/error/done).
// - Has to-do list (!indeterminate): blooms the determinate progress ring around a shrunken
//   breathing dot while working, and tucks the dot away smoothly when not working.
Item {
    id: root

    property real value: 0.0          // 0.0 .. 1.0
    property bool indeterminate: false
    property bool working: true
    property bool active: true
    property int size: 18
    property real strokeWidth: 2.4
    property color trackColor: Qt.rgba(1, 1, 1, 0.14)
    property color fillColor: Theme.m3Primary

    implicitWidth: size
    implicitHeight: size

    // Smoothly animated colors for state transitions (working <-> needs_input <-> error, light <-> dark)
    property color _animTrackColor: trackColor
    property color _animFillColor: fillColor
    Behavior on _animTrackColor { ColorAnimation { duration: 280; easing.type: Easing.InOutCubic } }
    Behavior on _animFillColor { ColorAnimation { duration: 280; easing.type: Easing.InOutCubic } }

    // Determinate sweep & step-completion ring pop springs
    property real _displayVal: Math.max(0.0, Math.min(1.0, value))
    property var _valSpring: ({ x: 0.0, v: 0.0 })
    property real _popScale: 1.0
    property var _popSpring: ({ x: 1.0, v: 0.0 })

    // Ring bloom (0 = hidden when no to-do list, 1 = visible when to-do list exists)
    property real _ringProg: indeterminate ? 0.0 : 1.0
    property var _ringSpring: ({ x: 0.0, v: 0.0 })

    // Dot size morph (1.0 = full breathing dot w/o checklist, 0.54 = shrunken dot inside ring)
    readonly property real _dotInnerScale: 0.54
    property real _dotSize: indeterminate ? 1.0 : _dotInnerScale
    property var _dotSizeSpring: ({ x: 1.0, v: 0.0 })

    // Dot presence (1.0 = shown while working or when no ring exists, 0.0 = tucked away when ring is idle/done)
    property real _dotVis: (working || indeterminate) ? 1.0 : 0.0
    property var _dotVisSpring: ({ x: 1.0, v: 0.0 })

    // Continuous smooth breathing oscillator (active only while working)
    property real _breathPhase: Math.PI * 0.5
    property real _breathAmp: working ? 1.0 : 0.0

    property bool _springRunning: false

    function _snapToTargets() {
        const clamped = Math.max(0.0, Math.min(1.0, value));
        _valSpring = { x: clamped, v: 0.0 };
        _displayVal = clamped;
        _popSpring = { x: 1.0, v: 0.0 };
        _popScale = 1.0;

        const rT = indeterminate ? 0.0 : 1.0;
        _ringSpring = { x: rT, v: 0.0 };
        _ringProg = rT;

        const dsT = indeterminate ? 1.0 : _dotInnerScale;
        _dotSizeSpring = { x: dsT, v: 0.0 };
        _dotSize = dsT;

        const dvT = (working || indeterminate) ? 1.0 : 0.0;
        _dotVisSpring = { x: dvT, v: 0.0 };
        _dotVis = dvT;

        _breathAmp = working ? 1.0 : 0.0;
        _springRunning = false;
    }

    Component.onCompleted: _snapToTargets()

    onValueChanged: {
        if (!active) {
            const clamped = Math.max(0.0, Math.min(1.0, value));
            _valSpring = { x: clamped, v: 0.0 };
            _displayVal = clamped;
            return;
        }
        const prev = _valSpring.x;
        const clamped = Math.max(0.0, Math.min(1.0, value));
        if (clamped > prev + 0.02 && !indeterminate && _ringProg > 0.75) {
            _popSpring = { x: 1.0, v: 2.2 };
        }
        _springRunning = true;
    }

    onIndeterminateChanged: {
        if (!active) {
            _snapToTargets();
        } else {
            _springRunning = true;
        }
    }

    onWorkingChanged: {
        if (!active) {
            _snapToTargets();
        } else {
            _springRunning = true;
        }
    }

    onActiveChanged: {
        if (!active) {
            _snapToTargets();
        }
    }

    FrameAnimation {
        running: root.active && (root._springRunning || root.working || root._breathAmp > 0.004)
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;
            let moving = false;

            // Smooth breathing amplitude & continuous oscillator (~1.9s period)
            const breathTarget = root.working ? 1.0 : 0.0;
            if (Math.abs(breathTarget - root._breathAmp) > 0.003) {
                root._breathAmp += (breathTarget - root._breathAmp) * Math.min(1.0, dt * 7.5);
                moving = true;
            } else {
                root._breathAmp = breathTarget;
            }
            if (root.working || root._breathAmp > 0.004) {
                root._breathPhase = (root._breathPhase + dt * 3.307) % (Math.PI * 2.0);
            }

            if (root._springRunning) {
                // Determinate sweep spring
                const sp = GlassPhysics.sliderThumb(b);
                const valTarget = Math.max(0.0, Math.min(1.0, root.value));
                if (GlassPhysics.stepSpring(root._valSpring, valTarget, sp.omega, sp.zeta, dt)) {
                    moving = true;
                }
                root._displayVal = Math.max(0.0, Math.min(1.0, root._valSpring.x));

                // Step-completion ring pop spring
                const pSp = GlassPhysics.dockIcon(b);
                if (GlassPhysics.stepSpring(root._popSpring, 1.0, pSp.omega, pSp.zeta, dt)) {
                    moving = true;
                }
                root._popScale = Math.max(0.7, root._popSpring.x);

                // Ring bloom / collapse spring
                const ringTarget = root.indeterminate ? 0.0 : 1.0;
                const rOmega = (ringTarget > 0.5) ? 15.5 : 19.5;
                const rZeta = (ringTarget > 0.5) ? GlassPhysics._z(0.68, b) : 0.94;
                if (GlassPhysics.stepSpring(root._ringSpring, ringTarget, rOmega, rZeta, dt)) {
                    moving = true;
                }
                root._ringProg = Math.max(0.0, root._ringSpring.x);

                // Breathing dot size morph spring (full dot <-> shrunken inner dot)
                const dsTarget = root.indeterminate ? 1.0 : root._dotInnerScale;
                const dsOmega = 15.0;
                const dsZeta = GlassPhysics._z(0.70, b);
                if (GlassPhysics.stepSpring(root._dotSizeSpring, dsTarget, dsOmega, dsZeta, dt)) {
                    moving = true;
                }
                root._dotSize = Math.max(0.25, root._dotSizeSpring.x);

                // Dot visibility spring (shown while working or when no ring; tucked away when idle/done with ring)
                const dvTarget = (root.working || root.indeterminate) ? 1.0 : 0.0;
                const dvOmega = (dvTarget > 0.5) ? 16.5 : 20.0;
                const dvZeta = (dvTarget > 0.5) ? GlassPhysics._z(0.66, b) : 0.94;
                if (GlassPhysics.stepSpring(root._dotVisSpring, dvTarget, dvOmega, dvZeta, dt)) {
                    moving = true;
                }
                root._dotVis = Math.max(0.0, root._dotVisSpring.x);

                if (!moving) root._springRunning = false;
            }
        }
    }

    readonly property real _cx: width * 0.5
    readonly property real _cy: height * 0.5
    readonly property real _rad: Math.max(3.0, Math.min(width, height) * 0.5 - strokeWidth * 0.5 - 0.5)

    // Smooth breathing wave 0..1
    readonly property real _breathWave: 0.5 - 0.5 * Math.cos(_breathPhase)
    readonly property real _dotVisClamped: Math.max(0.0, Math.min(1.0, _dotVis))
    readonly property real _ringClamped: Math.max(0.0, Math.min(1.0, _ringProg))

    // Determinate progress ring (present only when a to-do list exists)
    Shape {
        id: ringShape
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true
        visible: root._ringProg > 0.01
        opacity: root._ringClamped

        transform: Scale {
            xScale: (0.55 + 0.45 * root._ringProg) * root._popScale
            yScale: (0.55 + 0.45 * root._ringProg) * root._popScale
            origin.x: root._cx
            origin.y: root._cy
        }

        // Background track ring
        ShapePath {
            fillColor: "transparent"
            strokeColor: root._animTrackColor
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

        // Active determinate sweep arc
        ShapePath {
            fillColor: "transparent"
            strokeColor: root._displayVal > 0.002
                ? Qt.rgba(
                    root._animFillColor.r,
                    root._animFillColor.g,
                    root._animFillColor.b,
                    root._animFillColor.a * Math.min(1.0, root._displayVal / 0.025)
                )
                : "transparent"
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root._cx
                centerY: root._cy
                radiusX: root._rad
                radiusY: root._rad
                startAngle: -90
                sweepAngle: Math.max(0.1, 360.0 * root._displayVal)
            }
        }
    }

    // Soft breathing aura behind the dot (subtle living pulse while working)
    // Positioned directly from (_cx, _cy) without anchors.centerIn so Qt Quick never snaps center to an odd pixel.
    Rectangle {
        id: breathHalo
        readonly property real baseDiam: Math.max(10.0, root.size * 0.84)
        x: root._cx - baseDiam * 0.5
        y: root._cy - baseDiam * 0.5
        width: baseDiam
        height: baseDiam
        radius: baseDiam * 0.5
        color: root._animFillColor
        antialiasing: true
        visible: opacity > 0.005
        opacity: root._dotVisClamped * root._breathAmp * (0.08 + 0.20 * root._breathWave)

        transform: Scale {
            readonly property real s: root._dotSize * root._dotVis * (0.78 + 0.34 * root._breathWave)
            xScale: s
            yScale: s
            origin.x: breathHalo.baseDiam * 0.5
            origin.y: breathHalo.baseDiam * 0.5
        }
    }

    // Center breathing dot (full size when no to-do list; shrinks inside the ring when to-do list exists)
    Rectangle {
        id: breathDot
        readonly property real baseDiam: Math.max(6.0, root.size * 0.50)
        x: root._cx - baseDiam * 0.5
        y: root._cy - baseDiam * 0.5
        width: baseDiam
        height: baseDiam
        radius: baseDiam * 0.5
        color: root._animFillColor
        antialiasing: true
        visible: root._dotVis > 0.01
        opacity: root._dotVisClamped * (1.0 - root._breathAmp * (0.24 * (1.0 - root._breathWave)))

        transform: Scale {
            readonly property real breathMod: 1.0 + root._breathAmp * (-0.15 + 0.28 * root._breathWave)
            readonly property real s: root._dotSize * root._dotVis * breathMod
            xScale: s
            yScale: s
            origin.x: breathDot.baseDiam * 0.5
            origin.y: breathDot.baseDiam * 0.5
        }
    }
}
