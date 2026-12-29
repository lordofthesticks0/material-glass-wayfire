import QtQuick
import "../services"

// M3 progress bar with spring-eased fill, step-completion sweeping glint,
// and indeterminate sliding segment mode when no checklist exists.
Item {
    id: root

    property real value: 0.0          // 0.0 .. 1.0
    property bool indeterminate: false
    property bool active: true
    property real barWidth: 28
    property real barHeight: 4
    property color trackColor: Qt.rgba(1, 1, 1, 0.14)
    property color fillColor: Theme.m3Primary
    property int glintSeq: 0

    implicitWidth: barWidth
    implicitHeight: barHeight

    property real _displayVal: Math.max(0, Math.min(1, value))
    property var _valSpring: ({ x: 0.0, v: 0.0 })
    property bool _springRunning: false
    property real _indetPhase: 0.0
    property real _glintProgress: -1.0

    Component.onCompleted: {
        const clamped = Math.max(0, Math.min(1, value));
        _valSpring = { x: clamped, v: 0.0 };
        _displayVal = clamped;
    }

    onValueChanged: {
        const prev = _valSpring.x;
        const clamped = Math.max(0, Math.min(1, value));
        _springRunning = true;
        if (clamped > prev + 0.02 && !indeterminate && active) {
            triggerGlint();
        }
    }

    onGlintSeqChanged: {
        if (glintSeq > 0 && active) triggerGlint();
    }

    function triggerGlint() {
        glintAnim.restart();
    }

    NumberAnimation {
        id: glintAnim
        target: root
        property: "_glintProgress"
        from: -0.35
        to: 1.35
        duration: 440
        easing.type: Easing.InOutCubic
    }

    FrameAnimation {
        running: root.active && (root._springRunning || root.indeterminate)
        onTriggered: {
            const dt = frameTime > 0 ? Math.min(frameTime, 0.05) : 0.016;
            if (root.indeterminate) {
                root._indetPhase = (root._indetPhase + dt * 2.4) % (Math.PI * 2.0);
            }
            if (root._springRunning) {
                const b = GlassConfig.bouncy ? GlassConfig.bounceIntensity : 0.0;
                const sp = GlassPhysics.sliderThumb(b);
                const target = Math.max(0.0, Math.min(1.0, root.value));
                const moving = GlassPhysics.stepSpring(root._valSpring, target, sp.omega, sp.zeta, dt);
                root._displayVal = Math.max(0.0, Math.min(1.0, root._valSpring.x));
                if (!moving) root._springRunning = false;
            }
        }
    }

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height * 0.5
        color: root.trackColor
        clip: true

        Behavior on color { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }

        // Determinate fill
        Rectangle {
            visible: !root.indeterminate
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root._displayVal <= 0.004 ? 0 : Math.max(parent.height, parent.width * root._displayVal)
            radius: height * 0.5
            color: root.fillColor
            clip: true

            Behavior on color { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }

            // Bright sweeping tip glint on step completion
            Rectangle {
                visible: root._glintProgress > -0.34 && root._glintProgress < 1.34
                width: Math.max(10, parent.width * 0.45)
                height: parent.height
                x: root._glintProgress * parent.width - width * 0.5
                radius: height * 0.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.82) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
        }

        // Indeterminate sliding capsule
        Rectangle {
            visible: root.indeterminate
            readonly property real segW: Math.max(10, parent.width * 0.36)
            width: segW
            height: parent.height
            radius: height * 0.5
            x: (parent.width - segW) * (0.5 - 0.5 * Math.cos(root._indetPhase))
            color: root.fillColor

            Behavior on color { ColorAnimation { duration: 450; easing.type: Easing.InOutCubic } }
        }
    }
}
