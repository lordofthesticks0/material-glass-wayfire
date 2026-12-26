import QtQuick
import QtQuick.Layouts
import "../services"
import "../components"

Item {
    id: osdWin

    required property var backdrop
    property bool revealed: false

    visible: osdCard.opacity > 0.004 || (revealed && ShellState.osdVisible)

    Connections {
        target: ShellState
        function onOsdValueChanged() {
            if (osdWin.revealed && ShellState.osdVisible) {
                osdCard.pulse(1.6, 2.2);
                osdCard.triggerGlow(osdCard.width * Math.max(0.15, Math.min(0.85, ShellState.osdValue)), osdCard.height * 0.5, 0.55);
            }
        }
        function onOsdMutedChanged() {
            if (osdWin.revealed && ShellState.osdVisible) {
                osdCard.pulse(1.8, 2.4);
                osdCard.triggerGlow(osdCard.width * 0.5, osdCard.height * 0.5, 0.65);
            }
        }
    }

    GlassCard {
        id: osdCard
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 92
        width: ShellState.osdShowBar ? 256 : Math.max(192, toggleRow.implicitWidth + 36)
        height: 54
        radius: Theme.radiusPill
        elevated: true
        borderAlpha: 0.24
        backdrop: osdWin.backdrop
        bouncyReveal: true
        revealed: osdWin.revealed
        revealEdge: Item.Bottom

        readonly property color iconColor: ShellState.osdIcon === "mic_off"
            ? Theme.red
            : (ShellState.osdMuted ? Theme.textMuted : Theme.accent)

        // Meter HUD (Volume, Screen Brightness, Keyboard Backlight)
        RowLayout {
            visible: ShellState.osdShowBar
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            MaterialIcon {
                icon: ShellState.osdIcon
                size: 20
                color: osdCard.iconColor
            }

            Rectangle {
                Layout.fillWidth: true
                height: 8
                radius: 4
                color: Theme.isLight ? Theme.trackBg : Qt.rgba(1.0, 1.0, 1.0, 0.16)
                border.width: 1
                border.color: Theme.trackBorder
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * Math.max(0, Math.min(1, ShellState.osdValue))
                    radius: 4
                    color: ShellState.osdMuted ? Theme.textMuted : Theme.accent

                    Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
                }
            }

            Text {
                text: ShellState.osdText !== ""
                    ? ShellState.osdText
                    : (ShellState.osdMuted ? "Mute" : (Math.round(ShellState.osdValue * 100) + "%"))
                font.family: Theme.fontMono
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: Theme.textPrimary
                Layout.preferredWidth: 38
                horizontalAlignment: Text.AlignRight
            }
        }

        // Compact Toggle HUD (Microphone On / Off)
        Row {
            id: toggleRow
            visible: !ShellState.osdShowBar
            anchors.centerIn: parent
            spacing: 10

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: ShellState.osdIcon
                size: 20
                color: osdCard.iconColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: ShellState.osdText !== "" ? ShellState.osdText : ShellState.osdLabel
                font.family: Theme.fontSans
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }
        }
    }
}
