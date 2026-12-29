import QtQuick
import "../services"

// Expanded 48-bar real audio visualizer (CAVA) that doubles as an interactive scrubbable progress bar.
// Bars left of the playhead are colored with Theme.m3Primary, right with inactiveColor, with smooth
// sub-bar fractional blending at the exact playhead bar. Collapses to 3px dots when paused while
// keeping progress colors intact.
Item {
    id: root

    property real progress: 0.0           // 0.0 .. 1.0
    property bool playing: false
    property bool active: true
    property bool canSeek: false
    property var spectrum: []             // 48 floats 0..1 from IslandService.expandedSpectrum
    property bool spectrumActive: false
    property color activeColor: Theme.m3Primary
    property color inactiveColor: Qt.rgba(1, 1, 1, 0.25)

    signal seekRequested(real fraction)

    readonly property int barCount: 48
    readonly property real barWidth: 4.0
    readonly property real maxBarHeight: 28.0
    readonly property real minActiveHeight: 3.0
    readonly property real dotHeight: 3.0

    implicitWidth: 380
    implicitHeight: 32

    property bool _dragging: false
    property real _scrubFrac: 0.0
    property real _hoverFrac: -1.0
    property real _displayProgress: Math.max(0, Math.min(1, progress))
    property var _progSpring: ({ x: 0.0, v: 0.0 })
    property real _hoverLift: 0.0
    property var _liftSpring: ({ x: 0.0, v: 0.0 })
    property real _time: 0.0
    property real _pauseElapsed: 10.0
    property bool _settling: false
    property var _barHeights: {
        const a = [];
        for (let i = 0; i < 48; i++) a.push({ x: 3.0, v: 0.0 });
        return a;
    }

    Component.onCompleted: {
        const p = Math.max(0, Math.min(1, progress));
        _progSpring = { x: p, v: 0.0 };
        _displayProgress = p;
        _updateBarVisuals();
    }

    onProgressChanged: {
        if (!_dragging) _settling = true;
    }

    onPlayingChanged: {
        _pauseElapsed = 0.0;
        _settling = true;
    }

    onActiveColorChanged: _updateBarVisuals()
    onInactiveColorChanged: _updateBarVisuals()

    function _lerpColor(c1, c2, t) {
        const k = Math.max(0.0, Math.min(1.0, t));
        return Qt.rgba(
            c1.r + (c2.r - c1.r) * k,
            c1.g + (c2.g - c1.g) * k,
            c1.b + (c2.b - c1.b) * k,
            c1.a + (c2.a - c1.a) * k
        );
    }

    function _updateBarVisuals() {
        const n = root.barCount;
        const pBar = root._displayProgress * n;
        const hoverActive = root.canSeek && scrubArea.containsMouse && !root._dragging && root._hoverFrac >= 0;
        const hBar = hoverActive ? (root._hoverFrac * n) : -1;
        const ghostColor = Qt.rgba(root.activeColor.r, root.activeColor.g, root.activeColor.b, 0.46);

        for (let i = 0; i < n; i++) {
            const bar = barRep.itemAt(i);
            if (!bar) continue;

            const h = Math.max(root.dotHeight, root._barHeights[i].x);
            bar.height = h;
            bar.y = (root.height - h) * 0.5 - root._hoverLift;

            const frac = pBar - i;
            if (frac >= 1.0) {
                bar.color = root.activeColor;
            } else if (frac > 0.0) {
                bar.color = _lerpColor(root.inactiveColor, root.activeColor, frac);
            } else if (hoverActive && i < hBar && hBar > pBar) {
                bar.color = ghostColor;
            } else {
                bar.color = root.inactiveColor;
            }
        }
    }

    FrameAnimation {
        running: root.active && (root.playing || root._settling || root._dragging || scrubArea.containsMouse)
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            root._time += dt;
            root._pauseElapsed += dt;

            const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;
            const progTarget = root._dragging
                ? root._scrubFrac
                : Math.max(0.0, Math.min(1.0, root.progress));
            const pSp = GlassPhysics.sliderThumb(b);
            let anyMoving = GlassPhysics.stepSpring(root._progSpring, progTarget, pSp.omega, pSp.zeta, dt);
            root._displayProgress = Math.max(0.0, Math.min(1.0, root._progSpring.x));

            const liftTarget = (root.canSeek && (scrubArea.containsMouse || root._dragging)) ? 2.0 : 0.0;
            const lSp = GlassPhysics.dockIcon(b);
            if (GlassPhysics.stepSpring(root._liftSpring, liftTarget, lSp.omega, lSp.zeta, dt)) {
                anyMoving = true;
            }
            root._hoverLift = root._liftSpring.x;

            const riseOmega = 96.0;
            const riseZeta = 0.84;
            const fallOmega = 21.0;
            const fallZeta = 0.92;
            const spec = root.spectrum;
            const hasReal = root.spectrumActive && spec && spec.length >= root.barCount;

            for (let i = 0; i < root.barCount; i++) {
                const s = root._barHeights[i];
                let target = root.dotHeight;
                const stagger = i * 0.012;

                if (root.playing) {
                    if (hasReal) {
                        // Punchy transient shaping: strip low noise floor and boost peaks cleanly
                        const raw = spec[i] || 0.0;
                        const gated = Math.max(0.0, (raw - 0.04) / 0.96);
                        const shaped = Math.min(1.0, Math.pow(gated, 0.72) * 1.18);
                        target = root.minActiveHeight + (root.maxBarHeight - root.minActiveHeight) * shaped;
                    } else {
                        // Graceful punchy faux audio fallback if CAVA is absent or quiet
                        const normX = i / (root.barCount - 1);
                        const arch = 0.50 + 0.50 * Math.sin(normX * Math.PI);
                        const w = 0.45
                            + 0.34 * Math.sin(root._time * 6.4 + i * 0.48)
                            + 0.22 * Math.sin(root._time * 10.7 - i * 0.73)
                            + 0.12 * Math.cos(root._time * 15.2 + i * 1.19);
                        const punch = Math.pow(Math.max(0.0, Math.min(1.0, w)), 1.3);
                        target = root.minActiveHeight + (root.maxBarHeight - root.minActiveHeight) * arch * punch;
                    }
                    const rising = target >= s.x;
                    if (GlassPhysics.stepSpring(s, target, rising ? riseOmega : fallOmega, rising ? riseZeta : fallZeta, dt)) anyMoving = true;
                } else {
                    if (root._pauseElapsed >= stagger) {
                        target = root.dotHeight;
                        const sp = GlassPhysics.popoverClose();
                        if (GlassPhysics.stepSpring(s, target, sp.omega, sp.zeta, dt)) anyMoving = true;
                    } else {
                        anyMoving = true;
                    }
                }
            }

            root._updateBarVisuals();

            if (!root.playing && !anyMoving && !root._dragging && !scrubArea.containsMouse) {
                root._settling = false;
            }
        }
    }

    // 48 GPU rectangles spaced evenly across available width
    Item {
        id: barField
        anchors.fill: parent

        readonly property real gap: root.barCount > 1
            ? Math.max(1.0, (width - root.barCount * root.barWidth) / (root.barCount - 1))
            : 0.0

        Repeater {
            id: barRep
            model: root.barCount

            Rectangle {
                required property int index
                x: Math.round(index * (root.barWidth + barField.gap))
                width: root.barWidth
                height: root.dotHeight
                y: (root.height - height) * 0.5
                radius: width * 0.5
                color: root.inactiveColor
            }
        }
    }

    MouseArea {
        id: scrubArea
        anchors.fill: parent
        anchors.topMargin: -4
        anchors.bottomMargin: -4
        hoverEnabled: true
        cursorShape: root.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor

        function _fracFromX(mx) {
            return Math.max(0.0, Math.min(1.0, mx / Math.max(1.0, width)));
        }

        onEntered: root._settling = true
        onExited: {
            root._hoverFrac = -1.0;
            root._settling = true;
        }
        onPositionChanged: mouse => {
            const f = _fracFromX(mouse.x);
            root._hoverFrac = f;
            if (root._dragging && root.canSeek) {
                root._scrubFrac = f;
            }
        }
        onPressed: mouse => {
            if (!root.canSeek) return;
            root._dragging = true;
            root._scrubFrac = _fracFromX(mouse.x);
            root._settling = true;
        }
        onReleased: mouse => {
            if (!root._dragging) return;
            const f = _fracFromX(mouse.x);
            root._dragging = false;
            root._scrubFrac = f;
            root.seekRequested(f);
            root._settling = true;
        }
        onCanceled: {
            root._dragging = false;
            root._settling = true;
        }
    }
}
