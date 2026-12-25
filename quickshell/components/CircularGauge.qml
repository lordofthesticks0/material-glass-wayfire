import QtQuick
import "../services"

Item {
    id: root

    property real value: 0.0 // 0.0 to 1.0
    property string label: "CPU"
    property string valueText: Math.round(value * 100) + "%"
    property string icon: "memory"
    property color ringColor: Theme.accent
    property int ringSize: 58

    implicitWidth: ringSize + 8
    implicitHeight: ringSize + 24

    property real animatedValue: value
    Behavior on animatedValue {
        NumberAnimation { duration: 480; easing.type: Easing.OutCubic }
    }
    onAnimatedValueChanged: ringCanvas.requestPaint()
    onRingColorChanged: ringCanvas.requestPaint()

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
