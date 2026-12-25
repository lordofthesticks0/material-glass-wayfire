import QtQuick
import QtQuick.Layouts
import "../services"
import "../components"

Item {
    id: osdWin

    required property var backdrop

    visible: ShellState.osdVisible

    GlassCard {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 92
        width: 256
        height: 54
        radius: Theme.radiusPill
        elevated: true
        borderAlpha: 0.24
        backdrop: osdWin.backdrop

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            MaterialIcon {
                icon: ShellState.osdIcon
                size: 20
                color: ShellState.osdMuted ? Theme.textMuted : Theme.accent
            }

            Rectangle {
                Layout.fillWidth: true
                height: 8
                radius: 4
                color: Qt.rgba(1, 1, 1, 0.14)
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
                text: ShellState.osdMuted ? "Mute" : (Math.round(ShellState.osdValue * 100) + "%")
                font.family: Theme.fontMono
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: Theme.textPrimary
                Layout.preferredWidth: 38
                horizontalAlignment: Text.AlignRight
            }
        }
    }
}
