import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"
import "../components"

Item {
    id: calWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "calendar"

    property int monthOffset: 0

    readonly property date viewDate: {
        const d = new Date(SystemService.now.getFullYear(), SystemService.now.getMonth() + monthOffset, 1);
        return d;
    }

    readonly property var calendarCells: {
        const year = viewDate.getFullYear();
        const month = viewDate.getMonth();
        const firstDay = new Date(year, month, 1);
        // Monday-start index (0..6)
        const startPad = (firstDay.getDay() + 6) % 7;
        const daysInMonth = new Date(year, month + 1, 0).getDate();
        const prevMonthDays = new Date(year, month, 0).getDate();
        const today = SystemService.now;

        const cells = [];
        for (let i = startPad - 1; i >= 0; i--) {
            cells.push({ day: prevMonthDays - i, current: false, isToday: false });
        }
        for (let d = 1; d <= daysInMonth; d++) {
            const isT = (d === today.getDate() && month === today.getMonth() && year === today.getFullYear());
            cells.push({ day: d, current: true, isToday: isT });
        }
        while (cells.length < 42) {
            cells.push({ day: cells.length - (startPad + daysInMonth) + 1, current: false, isToday: false });
        }
        return cells;
    }

    GlassCard {
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 10
        anchors.horizontalCenter: parent.horizontalCenter
        width: 306
        implicitHeight: calCol.implicitHeight + 32
        radius: Theme.radiusLg
        elevated: true
        borderAlpha: 0.24
        backdrop: calWin.backdrop
        opacity: calWin.revealed ? 1.0 : 0.0
        scale: calWin.revealed ? 1.0 : 0.96
        transformOrigin: Item.Top

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

        MouseArea { anchors.fill: parent }

        // GNOME-STYLE INTERACTIVE CALENDAR
        ColumnLayout {
            id: calCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 10

            // Big Today Header
            Column {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: Qt.formatDateTime(SystemService.now, "dddd")
                    font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold
                    color: Theme.accent
                }
                Text {
                    text: Qt.formatDateTime(SystemService.now, "MMMM d, yyyy")
                    font.family: Theme.fontSans; font.pixelSize: 18; font.weight: Font.Bold
                    color: Theme.textPrimary
                }
            }

            // Month Navigation Row
            RowLayout {
                Layout.fillWidth: true
                Rectangle {
                    Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13
                    color: prevM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    MaterialIcon { anchors.centerIn: parent; icon: "chevron_left"; size: 18; color: Theme.textPrimary }
                    MouseArea { id: prevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: calWin.monthOffset -= 1 }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.formatDateTime(calWin.viewDate, "MMMM yyyy")
                    font.family: Theme.fontSans; font.pixelSize: 13; font.weight: Font.DemiBold
                    color: Theme.textPrimary
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: calWin.monthOffset = 0
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13
                    color: nextM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    MaterialIcon { anchors.centerIn: parent; icon: "chevron_right"; size: 18; color: Theme.textPrimary }
                    MouseArea { id: nextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: calWin.monthOffset += 1 }
                }
            }

            // Weekday Labels
            Grid {
                Layout.fillWidth: true
                columns: 7
                Repeater {
                    model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                    Text {
                        required property string modelData
                        width: 39; height: 20
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        text: modelData
                        font.family: Theme.fontSans; font.pixelSize: 10; font.weight: Font.DemiBold
                        color: Theme.textMuted
                    }
                }
            }

            // Day Cells
            Grid {
                Layout.fillWidth: true
                columns: 7
                rowSpacing: 4

                Repeater {
                    model: calWin.calendarCells

                    Item {
                        required property var modelData
                        width: 39
                        height: 30

                        Rectangle {
                            anchors.centerIn: parent
                            width: 28; height: 28; radius: 14
                            color: modelData.isToday ? Theme.accent : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: String(modelData.day)
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: modelData.isToday ? Font.Bold : Font.Normal
                                color: modelData.isToday
                                    ? Theme.accentFg
                                    : (modelData.current ? Theme.textPrimary : Theme.textMuted)
                                opacity: modelData.current ? 1.0 : 0.45
                            }
                        }
                    }
                }
            }
        }
    }
}
