import QtQuick
import "../services"

// Static system-themed Antigravity symbol indicator for Dynamic Island agent states.
// States: "thinking" | "tool" | "needs_input" | "error" | "done" | "idle"
Item {
    id: root

    property int size: 20
    property string stateName: "thinking"
    property bool active: true
    property color surfaceFg: "#ffffff"

    implicitWidth: size
    implicitHeight: size

    readonly property bool _isDone: stateName === "done"
    readonly property color orbColor: {
        if (stateName === "needs_input") return Theme.m3Tertiary;
        if (stateName === "error") return Theme.m3Error;
        return Theme.m3Primary;
    }

    // Static adaptive Material 3 Antigravity symbol
    AntigravityLogo {
        id: orbLogo
        anchors.centerIn: parent
        size: Math.max(13, Math.round(root.size * 0.90))
        baseColor: root.orbColor
        opacity: root._isDone ? 0.0 : 1.0

        Behavior on baseColor { ColorAnimation { duration: 280; easing.type: Easing.InOutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }

    // Completion check glyph for "done" peek banner
    MaterialIcon {
        anchors.centerIn: parent
        icon: "check_circle"
        size: Math.max(14, Math.round(root.size * 0.85))
        color: Theme.m3Primary
        opacity: root._isDone ? 1.0 : 0.0

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
}
