import QtQuick
import QtQuick.Shapes
import "../services"

// Vector Fedora logomark whose badge dynamically tracks Theme.accent while keeping
// the inner "f" glyph crisp white (clamping badge lightness for white-on-accent contrast).
Item {
    id: root

    property real size: 17
    property color badgeColor: Qt.hsla(
        Theme.accent.hslHue,
        Math.min(1.0, Theme.accent.hslSaturation * 1.08),
        Math.min(0.60, Theme.accent.hslLightness * 0.84),
        1.0
    )
    property color glyphColor: "#fafafa"

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    Shape {
        id: logoShape
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        transform: [
            Translate {
                x: -26.3168
                y: -106.8782
            },
            Scale {
                xScale: root.width / 45.086
                yScale: root.height / 45.086
            }
        ]

        // Outer Fedora droplet badge (replaces #51a2da blue with system accent)
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: root.badgeColor
            fillRule: ShapePath.WindingFill

            PathSvg {
                path: "m 48.859988,106.87821 c -12.444941,0 -22.53368,10.08309 -22.541794,22.52521 h -0.0014 v 17.44486 h 0.0014 c 0.0056,2.8247 2.297289,5.11246 5.123392,5.11246 0.0071,0 0.01799,0 0.02505,0 h 0.0014 17.399 c 12.446352,-0.007 22.53368,-10.09544 22.53368,-22.54074 0,-12.45058 -10.091561,-22.54179 -22.542147,-22.54179 z"
            }
        }

        // Inner white infinity-"f" glyph (kept crisp white)
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: root.glyphColor
            fillRule: ShapePath.WindingFill

            PathSvg {
                path: "m 53.42846,116.15238 c -3.51543,0 -6.620227,2.64725 -7.050263,6.11999 -0.02893,0.29069 -0.04269,0.5013 -0.0441,0.76483 -0.01517,4.69053 0.03034,9.67775 0.0014,14.19366 0,2.72309 -2.033764,4.57658 -4.580467,4.57658 -2.550936,0 -4.606925,-2.03694 -4.606925,-4.58082 0.04269,-2.79188 2.271183,-4.56 4.878211,-4.63691 h 0.02364 l 2.638778,-0.0222 v -3.7525 l -2.640189,0.018 c -4.74345,-0.0441 -8.516408,3.66995 -8.653991,8.39364 0,4.59176 3.778602,8.33861 8.359069,8.33861 4.321528,0 7.918097,-3.38032 8.310739,-7.60554 0.0568,-1.43862 0.03034,-3.33198 0.03034,-3.33198 0.0071,-0.7814 -0.01517,-0.49883 -0.0067,-2.05035 l 3.279775,-0.0222 c 2.539647,0.0194 2.514952,-3.80894 -0.02505,-3.75638 l -3.254727,0.0219 c 0,-1.9251 0.03034,-3.8421 0,-5.77109 0.0042,-1.66758 1.5875,-3.13937 3.340452,-3.13937 1.754012,0 3.607506,0.87666 3.607506,3.14325 0,0.32385 -0.0081,0.51153 -0.02611,0.63148 -0.195791,1.05127 0.523523,2.05316 1.581856,2.20486 1.058333,0.14993 2.028472,-0.61207 2.133247,-1.6757 0.06068,-0.42051 0.0635,-0.78987 0.0635,-1.16064 0,-3.99767 -3.574697,-6.90104 -7.360003,-6.90104 z"
            }
        }
    }
}
