import QtQuick
import QtQuick.Shapes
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
    property real innerValue: -1.0 // optional thin concentric inner ring (0..1); < 0 disables
    property color innerRingColor: ringColor
    property real innerStrokeWidth: 2.2

    implicitWidth: ringSize + 8
    implicitHeight: (showLabel && label !== "") ? (ringSize + 24) : ringSize

    property real animatedValue: value
    Behavior on animatedValue {
        NumberAnimation { duration: 480; easing.type: Easing.OutCubic }
    }

    readonly property bool _hasInnerRing: innerValue >= 0
    readonly property bool _hasValueText: valueText !== ""
    property real animatedInnerValue: Math.max(0.0, innerValue)
    Behavior on animatedInnerValue {
        NumberAnimation { duration: 480; easing.type: Easing.OutCubic }
    }

    readonly property real _cx: ringSize * 0.5
    readonly property real _cy: ringSize * 0.5
    readonly property real _radius: Math.max(4, ringSize * 0.5 - 4)
    readonly property real _innerRadius: Math.max(4, _radius - 5.4)
    readonly property real _clampedValue: Math.max(0.02, Math.min(1.0, animatedValue))
    readonly property real _innerClampedValue: animatedInnerValue <= 0.001 ? 0.0 : Math.max(0.02, Math.min(1.0, animatedInnerValue))
    readonly property real _markerRad: -Math.PI * 0.5 + Math.max(0.0, Math.min(1.0, markerValue)) * Math.PI * 2.0
    readonly property real _markerCos: Math.cos(_markerRad)
    readonly property real _markerSin: Math.sin(_markerRad)
    readonly property real _markerInnerR: _hasInnerRing ? (_radius - 2.3) : (_radius - 3.2)
    readonly property real _markerOuterR: _radius + 3.2

    Item {
        id: ringWrap
        width: root.ringSize
        height: root.ringSize
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top

        // GPU vector ring track + active arc (replaces CPU 2D Canvas)
        Shape {
            id: ringShape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Background ring track
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, Theme.isLight ? 0.14 : 0.10)
                strokeWidth: 5
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: root._cx
                    centerY: root._cy
                    radiusX: root._radius
                    radiusY: root._radius
                    startAngle: -90
                    sweepAngle: 360
                }
            }

            // Active progress arc
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.ringColor
                strokeWidth: 5
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: root._cx
                    centerY: root._cy
                    radiusX: root._radius
                    radiusY: root._radius
                    startAngle: -90
                    sweepAngle: 360 * root._clampedValue
                }
            }
        }

        // Optional thin concentric inner ring (e.g. 5h quota limit)
        Shape {
            visible: root._hasInnerRing
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Inner background track
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, Theme.isLight ? 0.10 : 0.08)
                strokeWidth: root.innerStrokeWidth
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: root._cx
                    centerY: root._cy
                    radiusX: root._innerRadius
                    radiusY: root._innerRadius
                    startAngle: -90
                    sweepAngle: 360
                }
            }

            // Inner active progress arc
            ShapePath {
                fillColor: "transparent"
                strokeColor: root._innerClampedValue > 0 ? root.innerRingColor : "transparent"
                strokeWidth: root.innerStrokeWidth
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: root._cx
                    centerY: root._cy
                    radiusX: root._innerRadius
                    radiusY: root._innerRadius
                    startAngle: -90
                    sweepAngle: 360 * root._innerClampedValue
                }
            }
        }

        // Optional pace/target radial tick mark
        Shape {
            visible: root.markerValue >= 0
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.isLight ? Qt.rgba(1, 1, 1, 0.78) : Qt.rgba(0, 0, 0, 0.48)
                strokeWidth: 3.2
                capStyle: ShapePath.RoundCap
                startX: root._cx + root._markerCos * root._markerInnerR
                startY: root._cy + root._markerSin * root._markerInnerR
                PathLine {
                    x: root._cx + root._markerCos * root._markerOuterR
                    y: root._cy + root._markerSin * root._markerOuterR
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.textPrimary
                strokeWidth: 1.6
                capStyle: ShapePath.RoundCap
                startX: root._cx + root._markerCos * root._markerInnerR
                startY: root._cy + root._markerSin * root._markerInnerR
                PathLine {
                    x: root._cx + root._markerCos * root._markerOuterR
                    y: root._cy + root._markerSin * root._markerOuterR
                }
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 0

            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                icon: root.icon
                size: root._hasValueText ? 14 : 20
                color: root.ringColor
            }
            Text {
                visible: root._hasValueText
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
