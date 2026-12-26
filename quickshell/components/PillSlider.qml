import QtQuick
import "../services"

Item {
    id: root

    property real value: 0.5
    property real minValue: 0.0
    property real maxValue: 1.0
    property string icon: "volume_up"
    property string label: ""
    property color fillColor: Theme.accent
    property bool muted: false

    signal moved(real newValue)
    signal iconClicked()

    implicitHeight: 34
    implicitWidth: 220

    readonly property real norm: Math.max(0, Math.min(1, (value - minValue) / Math.max(0.001, maxValue - minValue)))
    readonly property color activeFillFg: (root.fillColor === Theme.accent) ? Theme.accentFg : Theme.statusFg

    // Track
    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Theme.trackBg
        border.width: 1
        border.color: Theme.trackBorder
        clip: true

        // Active fill pill
        Rectangle {
            id: fillBar
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(height, track.width * root.norm)
            radius: height / 2
            color: root.muted ? Theme.switchTrackOff : root.fillColor
            opacity: root.muted ? 0.55 : 0.92

            Behavior on width {
                NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
            }
            Behavior on color {
                ColorAnimation { duration: Theme.animFast }
            }

            // Bouncy liquid-lens thumb highlight on right edge of fill
            Rectangle {
                id: sliderThumb
                anchors.right: parent.right
                anchors.rightMargin: 3
                anchors.verticalCenter: parent.verticalCenter
                width: parent.height - 6
                height: parent.height - 6
                radius: width / 2
                color: "#ffffff"
                border.width: Theme.isLight ? 1 : 0
                border.color: Theme.glassBorder
                opacity: dragArea.pressed ? 1.0 : 0.92

                SpringDriver {
                    id: thumbSpring
                    hovered: dragArea.containsMouse
                    pressed: dragArea.pressed
                    hoverScaleX: 1.12
                    hoverScaleY: 1.08
                    pressScaleX: 1.32
                    pressScaleY: 1.14
                }

                transform: Scale {
                    xScale: thumbSpring.scaleX
                    yScale: thumbSpring.scaleY
                    origin.x: sliderThumb.width * 0.5
                    origin.y: sliderThumb.height * 0.5
                }
            }
        }

        // Leading icon inside track
        MaterialIcon {
            id: leadIcon
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            icon: root.icon
            size: 16
            color: root.norm > 0.18 && !root.muted ? root.activeFillFg : Theme.textPrimary
            z: 2
        }

        // Percentage badge on right
        Text {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(root.value * 100) + "%"
            font.family: Theme.fontSans
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: root.norm > 0.84 && !root.muted ? root.activeFillFg : Theme.textSecondary
            z: 2
        }

        MouseArea {
            id: dragArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            function applyPos(mx) {
                const ratio = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                root.moved(root.minValue + ratio * (root.maxValue - root.minValue));
            }

            onPressed: mouse => {
                if (mouse.x < 34) {
                    root.iconClicked();
                } else {
                    applyPos(mouse.x);
                }
            }
            onPositionChanged: mouse => {
                if (pressed && mouse.x >= 26) {
                    applyPos(mouse.x);
                }
            }
            onWheel: wheel => {
                const step = (wheel.angleDelta.y > 0 ? 0.05 : -0.05);
                const next = Math.max(root.minValue, Math.min(root.maxValue, root.value + step));
                root.moved(next);
            }
        }
    }
}
