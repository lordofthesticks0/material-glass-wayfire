import QtQuick
import QtQuick.Shapes
import "../services"

// Playful zero-gravity bouncy orb loader for Antigravity agent states.
// Bounces symmetrically up and down with elastic turnaround squash/stretch (no shadow, no floor).
// States: "thinking" | "tool" | "needs_input" | "error" | "done" | "idle"
Item {
    id: root

    property int size: 20
    property string stateName: "thinking"
    property bool active: true
    property color surfaceFg: "#ffffff"

    implicitWidth: size
    implicitHeight: size

    readonly property color orbColor: {
        if (stateName === "needs_input") return Theme.m3Tertiary;
        if (stateName === "error") return Theme.m3Error;
        return Theme.m3Primary;
    }

    property real _phase: 0.0
    property real _orbitDeg: 0.0
    property real _bounceOffset: 0.0   // -1 = top peak, +1 = bottom peak (symmetric)
    property real _squashX: 1.0
    property real _squashY: 1.0
    property real _pulseScale: 1.0
    property real _shakeX: 0.0
    property real _shakeTime: 99.0
    property real _doneTime: 99.0
    property bool _isDone: stateName === "done"

    onStateNameChanged: {
        if (stateName === "error") {
            _shakeTime = 0.0;
        } else if (stateName === "done") {
            _doneTime = 0.0;
        }
    }

    readonly property bool _needsAnim: active && (
        stateName === "thinking"
        || stateName === "tool"
        || stateName === "needs_input"
        || (stateName === "error" && _shakeTime < 0.55)
        || (stateName === "done" && _doneTime < 0.85)
    )

    FrameAnimation {
        running: root._needsAnim
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            const st = root.stateName;

            if (st === "thinking" || st === "tool") {
                // Energetic symmetric up-and-down zero-gravity bounce
                const period = (st === "tool") ? 0.56 : 0.88;
                root._phase = (root._phase + (dt * Math.PI * 2.0) / period) % (Math.PI * 2.0);

                // Steepened harmonic bounce: zips briskly through center, elastic turnaround at BOTH peaks
                const raw = Math.sin(root._phase);
                const shaped = Math.sign(raw) * Math.pow(Math.abs(raw), 0.78);
                root._bounceOffset = shaped;

                // Symmetric squash at both top & bottom turnarounds, crisp vertical stretch mid-flight
                const peakProx = Math.pow(Math.abs(raw), 3.0);
                const midSpeed = Math.abs(Math.cos(root._phase));
                root._squashX = 1.0 + peakProx * 0.24 - midSpeed * 0.14;
                root._squashY = 1.0 - peakProx * 0.22 + midSpeed * 0.18;
                root._pulseScale = 1.0;
                root._shakeX = 0.0;

                if (st === "tool") {
                    root._orbitDeg = (root._orbitDeg + dt * 310.0) % 360.0;
                }
            } else if (st === "needs_input") {
                root._phase = (root._phase + (dt * Math.PI * 2.0) / 1.0) % (Math.PI * 2.0);
                root._bounceOffset = 0.0;
                root._squashX = 1.0;
                root._squashY = 1.0;
                root._pulseScale = 1.0 + 0.14 * (1.0 + Math.sin(root._phase));
                root._shakeX = 0.0;
            } else if (st === "error") {
                root._shakeTime += dt;
                root._bounceOffset = 0.0;
                root._squashX = 1.0;
                root._squashY = 1.0;
                root._pulseScale = 1.0;
                const decay = Math.exp(-root._shakeTime * 9.5);
                root._shakeX = Math.sin(root._shakeTime * 54.0) * 3.4 * decay;
                if (root._shakeTime >= 0.55) root._shakeX = 0.0;
            } else if (st === "done") {
                root._doneTime += dt;
                const t = Math.min(1.0, root._doneTime / 0.26);
                root._bounceOffset = -Math.sin(t * Math.PI);
                root._squashX = 1.0;
                root._squashY = 1.0;
                root._pulseScale = 1.0;
                root._shakeX = 0.0;
            }
        }
    }

    readonly property real _orbDia: Math.max(7, Math.round(root.size * 0.38))
    readonly property real _halfTravel: Math.max(3.5, (root.size - _orbDia) * 0.42)
    readonly property real _orbCenterY: root.size * 0.5 + root._bounceOffset * _halfTravel

    // Spinning orbital ring (shown only while a tool is actively executing)
    Item {
        id: orbitWrap
        anchors.centerIn: orbDot
        width: root.size * 0.90
        height: root.size * 0.52
        opacity: root.stateName === "tool" ? 0.90 : 0.0
        scale: root.stateName === "tool" ? 1.0 : 0.65
        rotation: -20

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(root.orbColor.r, root.orbColor.g, root.orbColor.b, 0.55)
                strokeWidth: 1.35
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: orbitWrap.width * 0.5
                    centerY: orbitWrap.height * 0.5
                    radiusX: orbitWrap.width * 0.44
                    radiusY: orbitWrap.height * 0.38
                    startAngle: root._orbitDeg
                    sweepAngle: 215
                }
            }
        }
    }

    // Expanding burst ring on "done" celebration
    Rectangle {
        visible: root._isDone && root._doneTime < 0.65
        anchors.centerIn: parent
        readonly property real _prog: Math.min(1.0, root._doneTime / 0.52)
        width: root.size * (0.45 + 0.65 * _prog)
        height: width
        radius: width * 0.5
        color: "transparent"
        border.width: 1.5
        border.color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, Math.max(0, 1.0 - _prog))
    }

    // The bouncy zero-gravity orb
    Rectangle {
        id: orbDot
        width: root._orbDia
        height: root._orbDia
        radius: width * 0.5
        x: (root.width - width) * 0.5 + root._shakeX
        y: root._orbCenterY - height * 0.5
        color: root.orbColor
        opacity: root._isDone ? Math.max(0.0, 1.0 - root._doneTime / 0.22) : 1.0

        Behavior on color { ColorAnimation { duration: 280; easing.type: Easing.InOutCubic } }

        transform: Scale {
            xScale: root._squashX * root._pulseScale
            yScale: root._squashY * root._pulseScale
            origin.x: orbDot.width * 0.5
            origin.y: orbDot.height * 0.5
        }
    }

    // Celebration check glyph
    MaterialIcon {
        anchors.centerIn: parent
        icon: "check_circle"
        size: Math.max(14, Math.round(root.size * 0.85))
        color: Theme.m3Primary
        opacity: root._isDone ? Math.min(1.0, Math.max(0.0, (root._doneTime - 0.14) / 0.20)) : 0.0
        scale: root._isDone
            ? (0.65 + 0.35 * Math.min(1.0, Math.max(0.0, (root._doneTime - 0.14) / 0.22)))
            : 0.5
    }
}
