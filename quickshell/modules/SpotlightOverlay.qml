import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../services"
import "../components"

Item {
    id: spotWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "spotlight" || modal.opacity > 0.004

    property string query: ""
    property int selectedIndex: 0

    function focusSearch() {
        if (!spotWin.visible) return;
        searchInput.forceActiveFocus();
    }

    function onOpened() {
        query = "";
        searchInput.text = "";
        selectedIndex = 0;
        focusSearch();
        focusDelay.restart();
    }

    Component.onCompleted: {
        if (visible) onOpened();
    }

    onVisibleChanged: {
        if (visible) onOpened();
    }

    onRevealedChanged: {
        if (revealed) focusSearch();
    }

    Connections {
        target: spotWin.Window.window
        ignoreUnknownSignals: true
        function onActiveChanged() {
            if (spotWin.Window.window && spotWin.Window.window.active && spotWin.visible) {
                spotWin.focusSearch();
            }
        }
    }

    Timer {
        id: focusDelay
        interval: 16
        onTriggered: spotWin.focusSearch()
    }

    // Safe inline calculator when query starts with '=' or looks like pure math
    readonly property string calcResult: {
        const raw = query.trim();
        if (raw.length < 2) return "";
        const expr = raw.startsWith("=") ? raw.slice(1).trim() : raw;
        if (!/^[0-9+\-*/().%\s^]+$/.test(expr) || !/[+\-*/%^]/.test(expr)) return "";
        try {
            const safe = expr.replace(/\^/g, "**");
            const val = Function('"use strict"; return (' + safe + ')')();
            if (typeof val === "number" && isFinite(val)) {
                return Number.isInteger(val) ? String(val) : String(Number(val.toFixed(6)));
            }
        } catch (e) {}
        return "";
    }

    readonly property var filteredApps: {
        const all = DesktopEntries.applications ? DesktopEntries.applications.values : [];
        const q = query.trim().toLowerCase();
        const scored = [];
        for (let i = 0; i < all.length; i++) {
            const app = all[i];
            if (!app || app.noDisplay) continue;
            const name = (app.name || "").toLowerCase();
            const generic = (app.genericName || "").toLowerCase();
            const comment = (app.comment || "").toLowerCase();
            const kw = (app.keywords ? String(app.keywords).toLowerCase() : "");
            if (q === "") {
                scored.push({ app: app, score: 1 });
            } else {
                let s = 0;
                if (name === q) s = 100;
                else if (name.startsWith(q)) s = 80;
                else if (name.indexOf(q) !== -1) s = 60;
                else if (generic.indexOf(q) !== -1) s = 40;
                else if (kw.indexOf(q) !== -1 || comment.indexOf(q) !== -1) s = 25;
                if (s > 0) scored.push({ app: app, score: s });
            }
        }
        scored.sort((a, b) => {
            if (b.score !== a.score) return b.score - a.score;
            return (a.app.name || "").localeCompare(b.app.name || "");
        });
        return scored.slice(0, 9).map(x => x.app);
    }

    function launchSelected() {
        if (calcResult !== "") {
            Quickshell.execDetached(["wl-copy", calcResult]);
            ShellState.closePopovers();
            return;
        }
        if (filteredApps.length > 0) {
            const idx = Math.max(0, Math.min(filteredApps.length - 1, selectedIndex));
            const app = filteredApps[idx];
            if (app) app.execute();
            ShellState.closePopovers();
        }
    }

    // Subtle dim scrim
    Rectangle {
        anchors.fill: parent
        color: Theme.scrimBg
        opacity: spotWin.revealed ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    GlassCard {
        id: modal
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(parent.height * 0.14)
        width: 580
        implicitHeight: spotCol.implicitHeight + 24
        radius: 22
        elevated: true
        borderAlpha: 0.26
        backdrop: spotWin.backdrop
        bouncyReveal: true
        revealed: spotWin.revealed
        revealEdge: Item.Top

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: spotCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            // SEARCH INPUT BAR
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                MaterialIcon {
                    icon: "search"
                    size: 22
                    color: Theme.accent
                    Layout.leftMargin: 6
                }

                TextInput {
                    id: searchInput
                    focus: true
                    Layout.fillWidth: true
                    height: 36
                    verticalAlignment: TextInput.AlignVCenter
                    text: spotWin.query
                    color: Theme.textPrimary
                    selectionColor: Theme.accentStrong
                    selectedTextColor: Theme.textPrimary
                    font.family: Theme.fontSans
                    font.pixelSize: 17
                    font.weight: Font.Medium
                    clip: true

                    onTextChanged: {
                        spotWin.query = text;
                        spotWin.selectedIndex = 0;
                    }

                    Keys.onEscapePressed: ShellState.closePopovers()
                    Keys.onReturnPressed: spotWin.launchSelected()
                    Keys.onEnterPressed: spotWin.launchSelected()
                    Keys.onDownPressed: {
                        if (spotWin.filteredApps.length > 0) {
                            spotWin.selectedIndex = (spotWin.selectedIndex + 1) % spotWin.filteredApps.length;
                        }
                    }
                    Keys.onUpPressed: {
                        if (spotWin.filteredApps.length > 0) {
                            spotWin.selectedIndex = (spotWin.selectedIndex - 1 + spotWin.filteredApps.length) % spotWin.filteredApps.length;
                        }
                    }

                    Text {
                        visible: searchInput.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Spotlight Search · Apps or math (= 1920 / 1.25)"
                        font.family: Theme.fontSans
                        font.pixelSize: 15
                        color: Theme.textMuted
                    }
                }

                Rectangle {
                    visible: spotWin.query !== ""
                    width: 24; height: 24; radius: 12
                    color: Theme.glassTile
                    MaterialIcon { anchors.centerIn: parent; icon: "close"; size: 14; color: Theme.textSecondary }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            searchInput.text = "";
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
            }

            // INLINE CALCULATOR RESULT
            Rectangle {
                visible: spotWin.calcResult !== ""
                Layout.fillWidth: true
                height: 54
                radius: Theme.radiusMd
                color: Theme.accentSoft
                border.width: 1
                border.color: Theme.accentBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    MaterialIcon { icon: "calculate"; size: 24; color: Theme.accent }
                    Text {
                        text: "= " + spotWin.calcResult
                        font.family: Theme.fontMono; font.pixelSize: 20; font.weight: Font.Bold
                        color: Theme.textPrimary
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "Enter to copy"
                        font.family: Theme.fontSans; font.pixelSize: 11
                        color: Theme.textSecondary
                    }
                }

                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: spotWin.launchSelected()
                }
            }

            // QUICK CHIPS WHEN QUERY IS EMPTY
            RowLayout {
                visible: spotWin.query === ""
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        { label: "Overview", ic: "view_cozy", act: "overview" },
                        { label: "Window Spread", ic: "grid_view", act: "scale" },
                        { label: "Screenshot", ic: "screenshot_region", act: "shot" },
                        { label: "Wayfire Settings", ic: "tune", act: "wcm" }
                    ]

                    Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        height: 30
                        radius: Theme.radiusPill
                        color: chipM.containsMouse ? Theme.accentSoft : Theme.glassTile
                        border.width: 1
                        border.color: chipM.containsMouse ? Theme.accentBorder : Theme.glassBorder

                        Row {
                            anchors.centerIn: parent
                            spacing: 5
                            MaterialIcon { icon: modelData.ic; size: 14; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: modelData.label; font.family: Theme.fontSans; font.pixelSize: 11; font.weight: Font.Medium; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                        }

                        MouseArea {
                            id: chipM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ShellState.closePopovers();
                                if (modelData.act === "overview") WayfireService.toggleOverview();
                                else if (modelData.act === "scale") WayfireService.toggleScale();
                                else if (modelData.act === "shot") Quickshell.execDetached([ShellState.homeDir + "/.local/bin/wf-screenshot", "area"]);
                                else if (modelData.act === "wcm") Quickshell.execDetached(["wcm"]);
                            }
                        }
                    }
                }
            }

            // APP RESULTS LIST
            Column {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: spotWin.filteredApps

                    Rectangle {
                        id: appRow
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: index === spotWin.selectedIndex

                        width: parent.width
                        height: 46
                        radius: Theme.radiusSm
                        color: isSelected ? Theme.accentSoft : (rowM.containsMouse ? Theme.glassTileHover : "transparent")
                        border.width: isSelected ? 1 : 0
                        border.color: Theme.accentBorder

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 12
                            spacing: 12

                            IconImage {
                                width: 30
                                height: 30
                                source: {
                                    const ic = modelData.icon || "";
                                    if (ic.startsWith("/")) return "file://" + ic;
                                    if (ic !== "") return Quickshell.iconPath(ic, true);
                                    return Quickshell.iconPath("application-x-executable", true);
                                }
                            }

                            Column {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: modelData.name || ""
                                    font.family: Theme.fontSans; font.pixelSize: 14; font.weight: Font.DemiBold
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight; width: parent.width
                                }
                                Text {
                                    visible: (modelData.comment || modelData.genericName || "") !== ""
                                    text: modelData.comment || modelData.genericName || ""
                                    font.family: Theme.fontSans; font.pixelSize: 11
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight; width: parent.width
                                }
                            }

                            // Quick Pin / Unpin button on hover or when pinned
                            Rectangle {
                                id: spotPinBtn
                                readonly property string appKey: appRow.modelData.id || appRow.modelData.name || ""
                                readonly property bool appPinned: ShellState.isPinned(appKey)
                                visible: appRow.isSelected || rowM.containsMouse || appPinned
                                width: 26
                                height: 26
                                radius: 13
                                color: spotPinM.containsMouse ? Theme.glassTileHover : "transparent"
                                z: 5

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: spotPinBtn.appPinned ? "keep" : "keep_off"
                                    size: 15
                                    color: spotPinBtn.appPinned ? Theme.accent : Theme.textMuted
                                }

                                MouseArea {
                                    id: spotPinM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        mouse.accepted = true;
                                        if (spotPinBtn.appPinned) {
                                            ShellState.unpinApp(spotPinBtn.appKey);
                                        } else {
                                            const d = appRow.modelData;
                                            ShellState.pinApp(
                                                d.id || d.name,
                                                d.name || d.id,
                                                d.icon || "",
                                                ["gtk-launch", (d.id || "").endsWith(".desktop") ? d.id : ((d.id || "") + ".desktop")]
                                            );
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: appRow.isSelected
                                text: "↵"
                                font.family: Theme.fontMono; font.pixelSize: 13
                                color: Theme.accent
                            }
                        }

                        MouseArea {
                            id: rowM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: spotWin.selectedIndex = appRow.index
                            onClicked: {
                                appRow.modelData.execute();
                                ShellState.closePopovers();
                            }
                        }
                    }
                }
            }
        }
    }
}
