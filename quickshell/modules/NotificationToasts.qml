import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../services"
import "../components"

Item {
    id: toastWin

    required property var backdrop
    readonly property alias hitRegionItem: toastCol

    visible: NotifService.toasts.length > 0

    Column {
        id: toastCol
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 12
        anchors.right: parent.right
        anchors.rightMargin: 14
        width: 344
        spacing: 10

        Repeater {
            model: NotifService.toasts

            GlassCard {
                id: toastCard
                required property var modelData
                width: toastCol.width
                implicitHeight: tRow.implicitHeight + 22
                radius: Theme.radiusMd
                elevated: true
                borderAlpha: 0.24
                backdrop: toastWin.backdrop

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotifService.removeToast(toastCard.modelData.id)
                }

                RowLayout {
                    id: tRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 12

                    Rectangle {
                        width: 36; height: 36; radius: 10
                        color: Theme.accentSoft
                        border.width: 1; border.color: Theme.accentBorder
                        Layout.alignment: Qt.AlignTop

                        IconImage {
                            anchors.centerIn: parent
                            width: 24; height: 24
                            visible: toastCard.modelData.appIcon !== ""
                            source: toastCard.modelData.appIcon ? Quickshell.iconPath(toastCard.modelData.appIcon, true) : ""
                        }

                        MaterialIcon {
                            anchors.centerIn: parent
                            visible: toastCard.modelData.appIcon === ""
                            icon: "notifications"
                            size: 19
                            color: Theme.accent
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            width: parent.width
                            Text {
                                text: toastCard.modelData.appName
                                font.family: Theme.fontSans; font.pixelSize: 11; font.weight: Font.DemiBold
                                color: Theme.accent
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Text {
                                text: toastCard.modelData.time
                                font.family: Theme.fontMono; font.pixelSize: 10
                                color: Theme.textMuted
                            }
                        }

                        Text {
                            visible: toastCard.modelData.summary !== ""
                            text: toastCard.modelData.summary
                            font.family: Theme.fontSans; font.pixelSize: 13; font.weight: Font.Bold
                            color: Theme.textPrimary
                            width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                        }

                        Text {
                            visible: toastCard.modelData.body !== ""
                            text: toastCard.modelData.body
                            font.family: Theme.fontSans; font.pixelSize: 12
                            color: Theme.textSecondary
                            width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
