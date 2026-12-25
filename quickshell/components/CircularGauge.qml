import QtQuick
import "../services"

Item {
    id: root

    property real value: 0.0 // 0.0 to 1.0
    property string label: "CPU"
    property bool showLabel: true
    property string valueText: Math.round(value * 100) + "%"
    property string icon: "memory"
    property color ringColor: Theme.accent
    property int ringSize: 58
    property real markerValue: -1.0 // optional radial tick mark (0..1); < 0 disables

    implicitWidth: ringSize + 8
    implicitHeight: (showLabel && label !== "") ? (ringSize + 24) : ringSize

    property real animatedValue: value
    Behavior on animatedValue {
        NumberAnimation { duration: 480; easing.type: Easing.OutCubic }
    }
    onAnimatedValueChanged: ringCanvas.requestPaint()
    onRingColorChanged: ringCanvas.requestPaint()
    onMarkerValueChanged: ringCanvas.requestPaint()

    Item {
        id: ringWrap
        width: root.ringSize
        height: root.ringSize
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top

        Canvas {
            id: ringCanvas
            anchors.fill: parent
            antialiasing: true
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const cx = width / 2;
                const cy = height / 2;
                const r = (Math.min(width, height) / 2) - 4;
                const start = -Math.PI / 2;
                const clamped = Math.max(0.02, Math.min(1.0, root.animatedValue));

                // Background ring track
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                ctx.strokeStyle = "rgba(255, 255, 255, 0.10)";
                ctx.lineWidth = 5;
                ctx.lineCap = "round";
                ctx.stroke();

                // Active arc
                ctx.beginPath();
                ctx.arc(cx, cy, r, start, start + Math.PI * 2 * clamped);
                ctx.strokeStyle = root.ringColor.toString();
                ctx.lineWidth = 5;
                ctx.lineCap = "round";
                ctx.stroke();

                // Optional pace/target radial tick mark
                if (root.markerValue >= 0) {
                    const pa = start + Math.max(0, Math.min(1, root.markerValue)) * Math.PI * 2;
                    const r0 = r - 3.2;
                    const r1 = r + 3.2;
                    const cosA = Math.cos(pa);
                    const sinA = Math.sin(pa);

                    ctx.beginPath();
                    ctx.moveTo(cx + cosA * r0, cy + sinA * r0);
                    ctx.lineTo(cx + cosA * r1, cy + sinA * r1);
                    ctx.strokeStyle = "rgba(0, 0, 0, 0.48)";
                    ctx.lineWidth = 3.2;
                    ctx.lineCap = "round";
                    ctx.stroke();

                    ctx.beginPath();
                    ctx.moveTo(cx + cosA * r0, cy + sinA * r0);
                    ctx.lineTo(cx + cosA * r1, cy + sinA * r1);
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.95)";
                    ctx.lineWidth = 1.6;
                    ctx.lineCap = "round";
                    ctx.stroke();
                }
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 0

            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                icon: root.icon
                size: 14
                color: root.ringColor
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.valueText
                font.family: Theme.fontSans
                font.pixelSize: 11
                font.weight: Font.Bold
                color: Theme.textPrimary
            }
        }
    }

    Text {
        visible: root.showLabel && root.label !== ""
        anchors.top: ringWrap.bottom
        anchors.topMargin: 5
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.label
        font.family: Theme.fontSans
        font.pixelSize: 11
        font.weight: Font.Medium
        color: Theme.textSecondary
    }
}
