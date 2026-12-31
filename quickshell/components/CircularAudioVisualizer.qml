import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import "../services"

// Circular 48-bar Material 3 real-time audio visualizer wrapping album art with a concentric
// track progress ring and bass-reactive M3 ambient glow. Zero idle CPU when paused and settled.
Item {
    id: root

    property real size: 168
    property real artSize: 92
    property string artUrl: ""
    property bool playing: false
    property bool active: true
    property real progress: 0.0           // 0.0 .. 1.0
    property var spectrum: []             // 48 floats 0..1 from IslandService.expandedSpectrum
    property bool spectrumActive: false

    readonly property int barCount: 48
    readonly property real barWidth: 3.2
    readonly property real minBarLength: 3.6
    readonly property real innerBarRadius: artSize * 0.5 + 12.0
    readonly property real maxBarLength: Math.max(14.0, size * 0.5 - innerBarRadius - 2.0)
    readonly property real progressRadius: artSize * 0.5 + 6.0

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    property real _time: 0.0
    property real _pauseElapsed: 10.0
    property bool _settling: false
    property real _bassEnergy: 0.0
    property var _bassSpring: ({ x: 0.0, v: 0.0 })
    property real _displayProgress: Math.max(0.0, Math.min(1.0, progress))
    property var _barSprings: {
        const a = [];
        for (let i = 0; i < 48; i++) a.push({ x: 3.6, v: 0.0 });
        return a;
    }

    Behavior on _displayProgress {
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }

    onProgressChanged: {
        _displayProgress = Math.max(0.0, Math.min(1.0, progress));
    }

    onPlayingChanged: {
        _pauseElapsed = 0.0;
        _settling = true;
    }

    function _lerpColor(c1, c2, t) {
        const k = Math.max(0.0, Math.min(1.0, t));
        return Qt.rgba(
            c1.r + (c2.r - c1.r) * k,
            c1.g + (c2.g - c1.g) * k,
            c1.b + (c2.b - c1.b) * k,
            c1.a + (c2.a - c1.a) * k
        );
    }

    function _barColorForIndex(i, energy) {
        const half = i < 24 ? i : (47 - i);
        const t = half / 23.0;
        const base = (t <= 0.5)
            ? _lerpColor(Theme.m3Primary, Theme.m3Tertiary, t * 2.0)
            : _lerpColor(Theme.m3Tertiary, Theme.m3Secondary, (t - 0.5) * 2.0);
        const lift = Math.max(0.0, Math.min(1.0, energy));
        const boosted = _lerpColor(base, Theme.m3OnPrimaryContainer, lift * 0.24);
        const alpha = root.playing ? (0.48 + 0.52 * lift) : 0.30;
        return Qt.rgba(boosted.r, boosted.g, boosted.b, alpha);
    }

    function _updateBars() {
        const span = Math.max(1.0, root.maxBarLength - root.minBarLength);
        for (let i = 0; i < root.barCount; i++) {
            const bar = barRep.itemAt(i);
            if (!bar) continue;
            const len = Math.max(root.minBarLength, root._barSprings[i].x);
            const energy = Math.max(0.0, Math.min(1.0, (len - root.minBarLength) / span));
            bar.barLength = len;
            bar.barColor = _barColorForIndex(i, energy);
        }
    }

    Component.onCompleted: _updateBars()

    Connections {
        target: Theme
        function onM3PrimaryChanged() { root._updateBars(); }
        function onM3SecondaryChanged() { root._updateBars(); }
        function onM3TertiaryChanged() { root._updateBars(); }
    }

    FrameAnimation {
        running: root.active && (root.playing || root._settling)
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            root._time += dt;
            root._pauseElapsed += dt;

            const spec = root.spectrum;
            const hasReal = root.spectrumActive && spec && spec.length >= root.barCount;
            const riseOmega = 88.0;
            const riseZeta = 0.84;
            const fallOmega = 19.0;
            const fallZeta = 0.90;

            let anyMoving = false;
            let bassSum = 0.0;

            for (let i = 0; i < root.barCount; i++) {
                const s = root._barSprings[i];
                const half = i < 24 ? i : (47 - i);
                const binIdx = (i < 24) ? Math.min(47, half * 2) : Math.min(47, half * 2 + 1);
                let target = root.minBarLength;

                if (root.playing) {
                    if (hasReal) {
                        const raw = spec[binIdx] || 0.0;
                        const gated = Math.max(0.0, (raw - 0.035) / 0.965);
                        const shaped = Math.min(1.0, Math.pow(gated, 0.72) * 1.18);
                        if (half < 5) bassSum += shaped;
                        target = root.minBarLength + (root.maxBarLength - root.minBarLength) * shaped;
                    } else {
                        const w = 0.42
                            + 0.30 * Math.sin(root._time * 2.8 + half * 0.45)
                            + 0.20 * Math.cos(root._time * 4.6 - half * 0.72)
                            + 0.12 * Math.sin(root._time * 6.9 + i * 0.31);
                        const shaped = Math.pow(Math.max(0.0, Math.min(1.0, w)), 1.35);
                        if (half < 5) bassSum += shaped;
                        target = root.minBarLength + (root.maxBarLength - root.minBarLength) * shaped * 0.75;
                    }
                    const rising = target >= s.x;
                    if (GlassPhysics.stepSpring(s, target, rising ? riseOmega : fallOmega, rising ? riseZeta : fallZeta, dt)) {
                        anyMoving = true;
                    }
                } else {
                    const stagger = half * 0.010;
                    if (root._pauseElapsed >= stagger) {
                        const sp = GlassPhysics.popoverClose();
                        if (GlassPhysics.stepSpring(s, root.minBarLength, sp.omega, sp.zeta, dt)) {
                            anyMoving = true;
                        }
                    } else {
                        anyMoving = true;
                    }
                }
            }

            const bassTarget = root.playing ? Math.min(1.0, bassSum / 10.0) : 0.0;
            if (GlassPhysics.stepSpring(root._bassSpring, bassTarget, 26.0, 0.88, dt)) {
                anyMoving = true;
            }
            root._bassEnergy = Math.max(0.0, Math.min(1.0, root._bassSpring.x));

            root._updateBars();

            if (!root.playing && !anyMoving) {
                root._settling = false;
            }
        }
    }

    // 1. Soft radial bass-reactive Material 3 ambient halo behind album art (concentric discs)
    Item {
        anchors.centerIn: parent
        width: root.size
        height: root.size
        scale: 0.96 + root._bassEnergy * 0.14
        opacity: root.playing ? (0.34 + root._bassEnergy * 0.36) : 0.14
        Behavior on opacity { NumberAnimation { duration: 240 } }

        Rectangle {
            anchors.centerIn: parent
            width: root.artSize + 52
            height: root.artSize + 52
            radius: width * 0.5
            color: Qt.rgba(Theme.m3Tertiary.r, Theme.m3Tertiary.g, Theme.m3Tertiary.b, 0.16)
        }

        Rectangle {
            anchors.centerIn: parent
            width: root.artSize + 28
            height: root.artSize + 28
            radius: width * 0.5
            color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.24)
        }
    }

    // 2. Concentric track progress ring hugging the circular album cover
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, Theme.isLight ? 0.16 : 0.14)
            strokeWidth: 2.5
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.size * 0.5
                centerY: root.size * 0.5
                radiusX: root.progressRadius
                radiusY: root.progressRadius
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: Theme.m3Primary
            strokeWidth: 2.8
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.size * 0.5
                centerY: root.size * 0.5
                radiusX: root.progressRadius
                radiusY: root.progressRadius
                startAngle: -90
                sweepAngle: 360 * Math.max(0.0, Math.min(1.0, root._displayProgress))
            }
        }
    }

    // 3. 48 radial capsule bars around the full 360° ring (100% GPU rectangles)
    Item {
        id: barRing
        anchors.fill: parent

        Repeater {
            id: barRep
            model: root.barCount

            Item {
                id: spoke
                required property int index
                property real barLength: root.minBarLength
                property color barColor: Theme.m3Primary

                // Place pivot at exact ring center, rotate outward by (index + 0.5) * 7.5°
                x: root.size * 0.5
                y: root.size * 0.5
                width: 0
                height: 0
                rotation: (index + 0.5) * (360.0 / root.barCount)

                Rectangle {
                    x: -root.barWidth * 0.5
                    y: -(root.innerBarRadius + spoke.barLength)
                    width: root.barWidth
                    height: spoke.barLength
                    radius: root.barWidth * 0.5
                    color: spoke.barColor
                    antialiasing: true
                }
            }
        }
    }

    // 4. Center circular album cover with subtle bass kick scale
    ClippingRectangle {
        id: artClip
        anchors.centerIn: parent
        width: root.artSize
        height: root.artSize
        radius: root.artSize * 0.5
        color: Qt.rgba(Theme.m3PrimaryContainer.r, Theme.m3PrimaryContainer.g, Theme.m3PrimaryContainer.b, 0.55)
        border.width: 1
        border.color: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, root.playing ? 0.55 : 0.25)
        scale: 1.0 + root._bassEnergy * 0.035

        MediaArtImage {
            anchors.fill: parent
            artUrl: root.artUrl
            fallbackIcon: "album"
            iconSize: Math.round(root.artSize * 0.42)
            iconColor: Theme.m3Primary
            pixelSize: Math.round(root.artSize * 1.5)
        }
    }
}
