import QtQuick
import QtQuick.Effects
import "../services"

Item {
    id: root

    property string text: ""
    property int maxChars: 0
    property string fontFamily: Theme.fontSans
    property int fontPixelSize: 13
    property int fontWeight: Font.Normal
    property color color: Theme.textPrimary
    property real gap: 32
    property real speedPxPerSec: 28
    property int pauseMs: 1800
    property real fadeWidth: 10
    property bool active: true

    readonly property bool shouldScroll: width > 0 && text.length > 0
        && ((maxChars > 0 && text.length > maxChars) || (primaryText.implicitWidth > width + 1))
    readonly property real stride: Math.max(primaryText.implicitWidth + gap, width + 4)
    readonly property int scrollDuration: Math.max(1200, Math.round((stride / Math.max(10, speedPxPerSec)) * 1000))
    readonly property real leftFadeFactor: shouldScroll
        ? Math.min(1.0, Math.min(scrollOffset, Math.max(0, stride - scrollOffset)) / Math.max(1, fadeWidth))
        : 0.0
    readonly property real _fadeStop: Math.min(0.45, fadeWidth / Math.max(1, width))

    property real scrollOffset: 0

    implicitWidth: primaryText.implicitWidth
    implicitHeight: primaryText.implicitHeight

    function resetScroll() {
        marqueeAnim.stop();
        scrollOffset = 0;
        if (shouldScroll && active) {
            marqueeAnim.start();
        }
    }

    onTextChanged: Qt.callLater(resetScroll)
    onShouldScrollChanged: Qt.callLater(resetScroll)
    onActiveChanged: Qt.callLater(resetScroll)
    onStrideChanged: Qt.callLater(resetScroll)

    // Alpha gradient mask for soft horizontal edge fade while scrolling
    Item {
        id: fadeMask
        anchors.fill: parent
        visible: false
        layer.enabled: root.shouldScroll

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 1.0 - root.leftFadeFactor) }
                GradientStop { position: root._fadeStop; color: "#ffffffff" }
                GradientStop { position: 1.0 - root._fadeStop; color: "#ffffffff" }
                GradientStop { position: 1.0; color: "#00ffffff" }
            }
        }
    }

    Item {
        id: viewport
        anchors.fill: parent
        clip: true
        layer.enabled: root.shouldScroll
        layer.smooth: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fadeMask
            maskThresholdMin: 0.0
            maskSpreadAtMin: 1.0
        }

        Text {
            id: primaryText
            x: -root.scrollOffset
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.family: root.fontFamily
            font.pixelSize: root.fontPixelSize
            font.weight: root.fontWeight
            color: root.color
            textFormat: Text.PlainText
        }

        Text {
            id: secondaryText
            visible: root.shouldScroll
            x: root.stride - root.scrollOffset
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.family: root.fontFamily
            font.pixelSize: root.fontPixelSize
            font.weight: root.fontWeight
            color: root.color
            textFormat: Text.PlainText
        }
    }

    SequentialAnimation {
        id: marqueeAnim
        running: root.shouldScroll && root.active
        loops: Animation.Infinite

        PauseAnimation { duration: root.pauseMs }
        NumberAnimation {
            target: root
            property: "scrollOffset"
            from: 0
            to: root.stride
            duration: root.scrollDuration
            easing.type: Easing.Linear
        }
        PropertyAction {
            target: root
            property: "scrollOffset"
            value: 0
        }
    }
}
