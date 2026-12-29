import QtQuick
import QtQuick.Shapes
import "../services"

// Vector Antigravity symbol dynamically tracking the Material 3 system accent
// (adaptive GPU Shape matching FedoraLogo.qml).
Item {
    id: root

    property real size: 17
    property color baseColor: Theme.accent
    property color logoColor: {
        const sat = Math.min(1.0, baseColor.hslSaturation * 1.12);
        const hue = Math.max(0.0, baseColor.hslHue);
        const lit = Theme.isLight
            ? Math.min(0.48, baseColor.hslLightness * 0.92)
            : Math.max(0.64, baseColor.hslLightness);
        return Qt.hsla(hue, sat, lit, baseColor.a);
    }

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    Shape {
        id: logoShape
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        transform: Scale {
            xScale: root.width / 207.0
            yScale: root.height / 207.0
        }

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: root.logoColor
            fillRule: ShapePath.WindingFill

            PathSvg {
                path: "M175.277 181.636C185.19 189.071 200.06 184.115 186.429 170.484C145.536 130.83 154.211 21.7824 103.404 21.7824C52.598 21.7824 61.2722 130.83 20.3793 170.484C5.50921 185.354 21.6185 189.071 31.532 181.636C69.9465 155.614 67.4681 109.764 103.404 109.764C139.34 109.764 136.862 155.614 175.277 181.636Z"
            }
        }
    }
}
