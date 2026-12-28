import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Shapes
import "../services"
import "../components"

Item {
    id: powerWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "power" || modal.opacity > 0.004

    // Remember the last action so the card copy doesn't flicker during close fade-out
    property string displayAction: ShellState.powerAction !== "" ? ShellState.powerAction : "shutdown"
    readonly property bool isReboot: displayAction === "reboot"
    readonly property color accentColor: isReboot ? Theme.accent : Theme.red
    readonly property string titleText: isReboot ? "Restarting" : "Shutting Down"
    readonly property string nowButtonText: isReboot ? "Restart Now" : "Shut Down Now"
    readonly property string iconName: isReboot ? "restart_alt" : "power_settings_new"
    readonly property int secondsLeft: Math.max(1, ShellState.powerCountdownSec)

    property real ringProgress: 1.0

    function grabFocus() {
        if (!powerWin.visible) return;
        keyScope.forceActiveFocus();
    }

    function startVisualCountdown() {
        if (ShellState.powerAction !== "") {
            displayAction = ShellState.powerAction;
        }
        ringAnim.stop();
        const remaining = ShellState.powerCountdownDeadlineMs > 0
            ? Math.max(0, ShellState.powerCountdownDeadlineMs - Date.now())
            : ShellState.powerCountdownTotalMs;
        ringProgress = Math.max(0.0, Math.min(1.0, remaining / ShellState.powerCountdownTotalMs));
        if (remaining > 0 && ShellState.activePopover === "power") {
            ringAnim.from = ringProgress;
            ringAnim.to = 0.0;
            ringAnim.duration = remaining;
            ringAnim.restart();
        }
        grabFocus();
        focusDelay.restart();
    }

    Component.onCompleted: {
        if (ShellState.activePopover === "power") startVisualCountdown();
    }

    onVisibleChanged: {
        if (visible && ShellState.activePopover === "power") {
            startVisualCountdown();
        } else if (!visible) {
            ringAnim.stop();
        }
    }

    onRevealedChanged: {
        if (revealed) grabFocus();
    }

    Connections {
        target: ShellState
        function onPowerActionChanged() {
            if (ShellState.powerAction !== "") {
                powerWin.displayAction = ShellState.powerAction;
                powerWin.startVisualCountdown();
            } else {
                ringAnim.stop();
            }
        }
        function onPowerCountdownDeadlineMsChanged() {
            if (ShellState.activePopover === "power" && ShellState.powerAction !== "") {
                powerWin.startVisualCountdown();
            }
        }
    }

    Connections {
        target: powerWin.Window.window
        ignoreUnknownSignals: true
        function onActiveChanged() {
            if (powerWin.Window.window && powerWin.Window.window.active && powerWin.visible) {
                powerWin.grabFocus();
            }
        }
    }

    Timer {
        id: focusDelay
        interval: 16
        onTriggered: powerWin.grabFocus()
    }

    NumberAnimation {
        id: ringAnim
        target: powerWin
        property: "ringProgress"
        easing.type: Easing.Linear
    }

    Item {
        id: keyScope
        focus: true
        Keys.onReturnPressed: event => {
            event.accepted = true;
            ShellState.executePowerActionNow();
        }
        Keys.onEnterPressed: event => {
            event.accepted = true;
            ShellState.executePowerActionNow();
        }
        Keys.onEscapePressed: event => {
            event.accepted = true;
            ShellState.cancelPowerAction();
        }
    }

    // Subtle full-screen dim scrim
    Rectangle {
        anchors.fill: parent
        color: Theme.scrimBg
        opacity: powerWin.revealed ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    GlassCard {
        id: modal
        anchors.centerIn: parent
        width: 336
        implicitHeight: contentCol.implicitHeight + 44
        radius: 24
        elevated: true
        borderAlpha: 0.28
        backdrop: powerWin.backdrop
        bouncyReveal: true
        revealed: powerWin.revealed
        revealEdge: Item.Center

        // Absorb clicks inside the card so fullCatcher only cancels on outside clicks
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            spacing: 16

            // Circular countdown ring with centered icon & live seconds
            Item {
                id: ringBox
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 82
                Layout.preferredHeight: 82

                readonly property real cx: width * 0.5
                readonly property real cy: height * 0.5
                readonly property real rad: width * 0.5 - 5

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Qt.rgba(Theme.m3OnSurface.r, Theme.m3OnSurface.g, Theme.m3OnSurface.b, Theme.isLight ? 0.14 : 0.12)
                        strokeWidth: 5
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: ringBox.cx
                            centerY: ringBox.cy
                            radiusX: ringBox.rad
                            radiusY: ringBox.rad
                            startAngle: -90
                            sweepAngle: 360
                        }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: powerWin.accentColor
                        strokeWidth: 5
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: ringBox.cx
                            centerY: ringBox.cy
                            radiusX: ringBox.rad
                            radiusY: ringBox.rad
                            startAngle: -90
                            sweepAngle: 360 * Math.max(0.0, Math.min(1.0, powerWin.ringProgress))
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 1

                    MaterialIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: powerWin.iconName
                        size: 20
                        color: powerWin.accentColor
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(powerWin.secondsLeft)
                        font.family: Theme.fontSans
                        font.pixelSize: 18
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        color: Theme.textPrimary
                    }
                }
            }

            // Title & live countdown copy
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: powerWin.titleText
                    font.family: Theme.fontSans
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: (powerWin.isReboot ? "Restarting in " : "Shutting down in ")
                        + powerWin.secondsLeft
                        + (powerWin.secondsLeft === 1 ? " second" : " seconds")
                    font.family: Theme.fontSans
                    font.pixelSize: 12.5
                    font.features: ({ "tnum": 1 })
                    color: Theme.textSecondary
                }
            }

            // Action row: Cancel + immediate Shut Down / Restart Now button
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: Theme.radiusSm
                    color: cancelM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                    }

                    MouseArea {
                        id: cancelM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.cancelPowerAction()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: Theme.radiusSm
                    color: powerWin.isReboot
                        ? (nowM.containsMouse ? Theme.accentStrong : Theme.accentSoft)
                        : (nowM.containsMouse ? Theme.dangerHover : Theme.dangerSoft)
                    border.width: 1
                    border.color: powerWin.isReboot ? Theme.accentBorder : Theme.dangerBorder
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: powerWin.nowButtonText
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: powerWin.accentColor
                    }

                    MouseArea {
                        id: nowM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.executePowerActionNow()
                    }
                }
            }
        }
    }
}
