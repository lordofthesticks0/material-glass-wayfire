import QtQuick
import "../services"

// Compact 5-bar faux audio visualizer (rounded caps, capsule envelope matching reference).
// Animates via a zero-idle-CPU FrameAnimation while playing; springs down to 3px dots
// left-to-right staggered by 30ms when paused. Tapping directly toggles playback.
Item {
    id: root

    property bool playing: false
    property bool active: true
    property bool clickable: true
    property color barColor: Theme.m3Primary
    property color pausedColor: Qt.rgba(Theme.m3Primary.r, Theme.m3Primary.g, Theme.m3Primary.b, 0.45)

    signal toggled()

    readonly property int barCount: 5
    readonly property real barWidth: 2.5
    readonly property real barGap: 2.0
    readonly property real maxBarHeight: 14.0
    readonly property real dotHeight: 3.0

    // Capsule envelope (outer short -> center tallest) matching reference aesthetic
    readonly property var _envelope: [0.58, 0.84, 1.0, 0.84, 0.58]
    readonly property var _freqs: [5.4, 7.1, 6.2, 7.8, 5.9]
    readonly property var _phases: [0.2, 1.7, 3.1, 4.6, 2.3]

    implicitWidth: 26
    implicitHeight: 20

    property real _time: 0.0
    property real _stateElapsed: 10.0
    property bool _settling: false
    property var _springs: [
        { x: 3.0, v: 0.0 },
        { x: 3.0, v: 0.0 },
        { x: 3.0, v: 0.0 },
        { x: 3.0, v: 0.0 },
        { x: 3.0, v: 0.0 }
    ]

    onPlayingChanged: {
        _stateElapsed = 0.0;
        _settling = true;
    }

    SpringDriver {
        id: tapSpring
        hovered: root.clickable && hitArea.containsMouse
        pressed: root.clickable && hitArea.pressed
        hoverScaleX: 1.08; hoverScaleY: 1.08
        pressScaleX: 0.88; pressScaleY: 0.88
    }

    Item {
        id: barsContainer
        anchors.centerIn: parent
        width: root.barCount * root.barWidth + (root.barCount - 1) * root.barGap
        height: root.maxBarHeight

        transform: Scale {
            xScale: tapSpring.scaleX
            yScale: tapSpring.scaleY
            origin.x: barsContainer.width * 0.5
            origin.y: barsContainer.height * 0.5
        }

        Repeater {
            id: barRep
            model: root.barCount

            Rectangle {
                required property int index
                x: index * (root.barWidth + root.barGap)
                width: root.barWidth
                height: root.dotHeight
                y: (barsContainer.height - height) * 0.5
                radius: width * 0.5
                color: root.playing ? root.barColor : root.pausedColor

                Behavior on color { ColorAnimation { duration: 240; easing.type: Easing.InOutCubic } }
            }
        }
    }

    FrameAnimation {
        running: root.active && (root.playing || root._settling)
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            root._time += dt;
            root._stateElapsed += dt;

            const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;
            const sp = root.playing ? GlassPhysics.dockIcon(b) : GlassPhysics.popoverClose();
            let anyMoving = false;

            for (let i = 0; i < root.barCount; i++) {
                const stagger = i * 0.030;
                const s = root._springs[i];
                let target = root.dotHeight;

                if (root.playing) {
                    if (root._stateElapsed >= stagger) {
                        const f = root._freqs[i];
                        const p = root._phases[i];
                        const wave = 0.5 + 0.30 * Math.sin(root._time * f + p)
                            + 0.20 * Math.sin(root._time * (f * 1.63) + p * 2.1);
                        const env = root._envelope[i];
                        target = root.dotHeight + (root.maxBarHeight * env - root.dotHeight) * Math.max(0.12, Math.min(1.0, wave));
                    } else {
                        target = s.x;
                        anyMoving = true;
                    }
                } else {
                    if (root._stateElapsed >= stagger) {
                        target = root.dotHeight;
                    } else {
                        target = s.x;
                        anyMoving = true;
                    }
                }

                const moving = GlassPhysics.stepSpring(s, target, sp.omega, sp.zeta, dt);
                if (moving) anyMoving = true;

                const bar = barRep.itemAt(i);
                if (bar) {
                    bar.height = Math.max(root.dotHeight, s.x);
                }
            }

            if (!root.playing && !anyMoving) {
                root._settling = false;
            }
        }
    }

    MouseArea {
        id: hitArea
        anchors.fill: parent
        enabled: root.clickable
        hoverEnabled: root.clickable
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: mouse => {
            mouse.accepted = true;
            tapSpring.kick(-0.5, -0.5, 0);
            root.toggled();
        }
    }
}
