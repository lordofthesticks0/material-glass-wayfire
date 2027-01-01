import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import Quickshell
import "../services"
import "../components"

Item {
    id: displayWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "displays" || modal.opacity > 0.004

    readonly property var modeItems: [
        {
            id: "builtin-only",
            title: "Built-in Only",
            subtitle: "Laptop screen",
            keyLabel: "1",
            requiresExternal: false
        },
        {
            id: "mirror",
            title: "Mirror",
            subtitle: "Same on all",
            keyLabel: "2",
            requiresExternal: true
        },
        {
            id: "extend",
            title: "Extend",
            subtitle: "Span desktop",
            keyLabel: "3",
            requiresExternal: true
        },
        {
            id: "external-only",
            title: "External Only",
            subtitle: "Second screen",
            keyLabel: "4",
            requiresExternal: true
        }
    ]

    readonly property var extendSides: [
        { id: "left",  label: "Left",  icon: "west" },
        { id: "right", label: "Right", icon: "east" },
        { id: "above", label: "Above", icon: "north" },
        { id: "below", label: "Below", icon: "south" }
    ]

    readonly property var scaleSteps: [1.0, 1.25, 1.5, 1.75, 2.0]

    property int selectedIndex: 0

    readonly property string selectedModeId: (selectedIndex >= 0 && selectedIndex < modeItems.length)
        ? modeItems[selectedIndex].id
        : "builtin-only"

    readonly property bool showExtendPlacement: DisplayService.hasExternal
        && (DisplayService.activeMode === "extend" || selectedModeId === "extend")

    function isModeAvailable(item) {
        if (!item) return false;
        return !item.requiresExternal || DisplayService.hasExternal;
    }

    function indexForMode(modeId) {
        for (let i = 0; i < modeItems.length; i++) {
            if (modeItems[i].id === modeId) return i;
        }
        return 0;
    }

    function syncSelectionToActive() {
        selectedIndex = indexForMode(DisplayService.effectiveMode);
    }

    function grabFocus() {
        if (!displayWin.visible) return;
        keyScope.forceActiveFocus();
    }

    function onOpened() {
        DisplayService.refresh();
        syncSelectionToActive();
        grabFocus();
        focusDelay.restart();
    }

    function moveSelection(delta) {
        const count = modeItems.length;
        for (let step = 1; step <= count; step++) {
            const next = (selectedIndex + delta * step + count * 4) % count;
            if (isModeAvailable(modeItems[next])) {
                selectedIndex = next;
                return;
            }
        }
    }

    function activateModeByIndex(idx) {
        if (idx < 0 || idx >= modeItems.length) return;
        const item = modeItems[idx];
        if (!isModeAvailable(item)) return;
        selectedIndex = idx;
        DisplayService.applyMode(item.id, item.id === "extend" ? DisplayService.extendSide : "");
    }

    function stepScale(disp, delta) {
        if (!disp || !disp.name) return;
        const cur = Number(disp.scale || 1.0);
        let closestIdx = 0;
        let bestDiff = 999;
        for (let i = 0; i < scaleSteps.length; i++) {
            const d = Math.abs(scaleSteps[i] - cur);
            if (d < bestDiff) {
                bestDiff = d;
                closestIdx = i;
            }
        }
        const nextIdx = Math.max(0, Math.min(scaleSteps.length - 1, closestIdx + delta));
        if (Math.abs(scaleSteps[nextIdx] - cur) > 0.01) {
            DisplayService.setScale(disp.name, scaleSteps[nextIdx]);
        }
    }

    function formatScale(val) {
        const n = Number(val || 1.0);
        return (Math.round(n * 100) / 100) + "×";
    }

    function displayStatusLabel(disp) {
        if (!disp) return "";
        if (disp.mirrorOf && disp.mirrorOf !== "") return "Mirroring " + disp.mirrorOf;
        if (!disp.enabled) return "Off";
        if (disp.name === DisplayService.primaryOutput && DisplayService.hasExternal) return "Primary";
        return "Active";
    }

    Component.onCompleted: {
        if (ShellState.activePopover === "displays") onOpened();
    }

    onVisibleChanged: {
        if (visible && ShellState.activePopover === "displays") {
            onOpened();
        }
    }

    onRevealedChanged: {
        if (revealed) grabFocus();
    }

    Connections {
        target: DisplayService
        function onActiveModeChanged() {
            if (displayWin.visible) displayWin.syncSelectionToActive();
        }
    }

    Connections {
        target: displayWin.Window.window
        ignoreUnknownSignals: true
        function onActiveChanged() {
            if (displayWin.Window.window && displayWin.Window.window.active && displayWin.visible) {
                displayWin.grabFocus();
            }
        }
    }

    Timer {
        id: focusDelay
        interval: 20
        onTriggered: displayWin.grabFocus()
    }

    Item {
        id: keyScope
        focus: true

        Keys.onEscapePressed: event => {
            event.accepted = true;
            ShellState.closePopovers();
        }
        Keys.onLeftPressed: event => {
            event.accepted = true;
            displayWin.moveSelection(-1);
        }
        Keys.onUpPressed: event => {
            event.accepted = true;
            displayWin.moveSelection(-1);
        }
        Keys.onRightPressed: event => {
            event.accepted = true;
            displayWin.moveSelection(1);
        }
        Keys.onDownPressed: event => {
            event.accepted = true;
            displayWin.moveSelection(1);
        }
        Keys.onTabPressed: event => {
            event.accepted = true;
            displayWin.moveSelection(1);
        }
        Keys.onBacktabPressed: event => {
            event.accepted = true;
            displayWin.moveSelection(-1);
        }
        Keys.onReturnPressed: event => {
            event.accepted = true;
            displayWin.activateModeByIndex(displayWin.selectedIndex);
        }
        Keys.onEnterPressed: event => {
            event.accepted = true;
            displayWin.activateModeByIndex(displayWin.selectedIndex);
        }
        Keys.onSpacePressed: event => {
            event.accepted = true;
            displayWin.activateModeByIndex(displayWin.selectedIndex);
        }
        Keys.onPressed: event => {
            if (event.key >= Qt.Key_1 && event.key <= Qt.Key_4) {
                const idx = event.key - Qt.Key_1;
                displayWin.activateModeByIndex(idx);
                event.accepted = true;
            }
        }
    }

    // Subtle full-screen dim scrim matching ScreenSharePicker & PowerCountdownOverlay
    Rectangle {
        anchors.fill: parent
        color: Theme.scrimBg
        opacity: displayWin.revealed ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    GlassCard {
        id: modal
        anchors.centerIn: parent
        width: Math.min(640, parent.width - 48)
        implicitHeight: Math.min(parent.height - 96, contentCol.implicitHeight + 40)
        height: implicitHeight
        radius: 24
        elevated: true
        borderAlpha: 0.28
        backdrop: displayWin.backdrop
        bouncyReveal: true
        revealed: displayWin.revealed
        revealEdge: Item.Center

        // Absorb clicks inside the card so OverlayHost's fullCatcher only closes on outside clicks
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            spacing: 14

            // HEADER
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: Theme.radiusSm
                    color: Theme.accentSoft
                    border.width: 1
                    border.color: Theme.accentBorder

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: DisplayService.modeIcon
                        size: 20
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: "Display Mode"
                        font.family: Theme.fontSans
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: DisplayService.hasExternal
                            ? (DisplayService.displayCount + " displays connected · " + DisplayService.modeLabel)
                            : "1 display connected · Plug in an external display to Extend or Mirror"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        color: Theme.textSecondary
                        elide: Text.ElideRight
                    }
                }

                // Refresh button
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: refreshM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder
                    Behavior on color { ColorAnimation { duration: 120 } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "refresh"
                        size: 16
                        color: Theme.textSecondary
                    }

                    MouseArea {
                        id: refreshM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DisplayService.refresh()
                    }
                }

                // Close icon button
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: closeM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder
                    Behavior on color { ColorAnimation { duration: 120 } }

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "close"
                        size: 16
                        color: Theme.textSecondary
                    }

                    MouseArea {
                        id: closeM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.closePopovers()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
            }

            // 4 PROJECTION MODE CARDS (Built-in Only / Mirror / Extend / External Only)
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Repeater {
                    model: displayWin.modeItems

                    delegate: Rectangle {
                        id: modeCard
                        required property var modelData
                        required property int index

                        readonly property bool available: displayWin.isModeAvailable(modelData)
                        readonly property bool isActive: DisplayService.effectiveMode === modelData.id
                        readonly property bool isFocused: index === displayWin.selectedIndex

                        Layout.fillWidth: true
                        Layout.preferredHeight: 132
                        radius: Theme.radiusMd
                        opacity: available ? 1.0 : 0.42
                        color: isActive
                            ? Theme.accentSoft
                            : (modeMouse.containsMouse && available ? Theme.glassTileHover : Theme.glassTile)
                        border.width: (isActive || isFocused) ? 2 : 1
                        border.color: isActive
                            ? Theme.accent
                            : (isFocused && available
                                ? Theme.accentBorder
                                : (modeMouse.containsMouse && available ? Theme.glassBorderStrong : Theme.glassBorder))

                        Behavior on color { ColorAnimation { duration: 130 } }
                        Behavior on border.color { ColorAnimation { duration: 130 } }
                        Behavior on opacity { NumberAnimation { duration: 150 } }

                        SpringDriver {
                            id: cardSpring
                            hovered: modeMouse.containsMouse && modeCard.available
                            pressed: modeMouse.pressed && modeCard.available
                            hoverScaleX: 1.025; hoverScaleY: 1.03
                            pressScaleX: 0.965; pressScaleY: 0.96
                        }
                        transform: Scale {
                            xScale: cardSpring.scaleX; yScale: cardSpring.scaleY
                            origin.x: modeCard.width * 0.5; origin.y: modeCard.height * 0.5
                        }

                        // Top-left number shortcut pill
                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.margins: 8
                            width: 20
                            height: 20
                            radius: 6
                            color: modeCard.isActive ? Theme.accentStrong : Theme.inputBg
                            border.width: 1
                            border.color: modeCard.isActive ? Theme.accentBorder : Theme.glassBorder

                            Text {
                                anchors.centerIn: parent
                                text: modeCard.modelData.keyLabel
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: modeCard.isActive ? Theme.accent : Theme.textMuted
                            }
                        }

                        // Top-right active checkmark badge
                        Rectangle {
                            visible: modeCard.isActive
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 8
                            width: 20
                            height: 20
                            radius: 10
                            color: Theme.accent

                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: "check"
                                size: 13
                                color: Theme.accentFg
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.topMargin: 28
                            anchors.bottomMargin: 10
                            spacing: 8

                            // Mini dual-screen schematic illustration
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 50

                                readonly property bool leftLit: modeCard.modelData.id === "builtin-only"
                                    || modeCard.modelData.id === "mirror"
                                    || modeCard.modelData.id === "extend"
                                readonly property bool rightLit: modeCard.modelData.id === "mirror"
                                    || modeCard.modelData.id === "extend"
                                    || modeCard.modelData.id === "external-only"

                                Row {
                                    anchors.centerIn: parent
                                    spacing: modeCard.modelData.id === "mirror" ? -6 : 6

                                    // Left: Built-in laptop silhouette
                                    Column {
                                        anchors.bottom: parent.bottom
                                        spacing: 2
                                        z: modeCard.modelData.id === "mirror" ? 2 : 1

                                        Rectangle {
                                            width: 42
                                            height: 28
                                            radius: 4
                                            color: parent.parent.parent.leftLit
                                                ? (modeCard.isActive ? Theme.accentStrong : Theme.accentSoft)
                                                : Theme.inputBg
                                            border.width: parent.parent.parent.leftLit ? 1.5 : 1
                                            border.color: parent.parent.parent.leftLit
                                                ? Theme.accent
                                                : Theme.glassBorder

                                            // Tiny screen indicator
                                            Text {
                                                anchors.centerIn: parent
                                                text: modeCard.modelData.id === "mirror" ? "1" : (modeCard.modelData.id === "extend" ? "1" : "")
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                color: Theme.accent
                                                visible: text !== ""
                                            }
                                            Rectangle {
                                                visible: modeCard.modelData.id === "builtin-only"
                                                anchors.centerIn: parent
                                                width: 18
                                                height: 10
                                                radius: 2
                                                color: Theme.accent
                                                opacity: 0.55
                                            }
                                        }

                                        // Laptop base hinge
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 48
                                            height: 3
                                            radius: 1.5
                                            color: parent.parent.parent.leftLit ? Theme.accent : Theme.textMuted
                                            opacity: parent.parent.parent.leftLit ? 0.75 : 0.35
                                        }
                                    }

                                    // Right: External desktop display silhouette
                                    Column {
                                        anchors.bottom: parent.bottom
                                        spacing: 2
                                        z: 1

                                        Rectangle {
                                            width: 46
                                            height: 32
                                            radius: 4
                                            color: parent.parent.parent.rightLit
                                                ? (modeCard.isActive ? Theme.accentStrong : Theme.accentSoft)
                                                : Theme.inputBg
                                            border.width: parent.parent.parent.rightLit ? 1.5 : 1
                                            border.color: parent.parent.parent.rightLit
                                                ? Theme.accent
                                                : Theme.glassBorder

                                            Text {
                                                anchors.centerIn: parent
                                                text: modeCard.modelData.id === "mirror" ? "1" : (modeCard.modelData.id === "extend" ? "2" : "")
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                color: Theme.accent
                                                visible: text !== ""
                                            }
                                            Rectangle {
                                                visible: modeCard.modelData.id === "external-only"
                                                anchors.centerIn: parent
                                                width: 20
                                                height: 12
                                                radius: 2
                                                color: Theme.accent
                                                opacity: 0.55
                                            }
                                        }

                                        // Monitor stand
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 16
                                            height: 3
                                            radius: 1.5
                                            color: parent.parent.parent.rightLit ? Theme.accent : Theme.textMuted
                                            opacity: parent.parent.parent.rightLit ? 0.75 : 0.35
                                        }
                                    }
                                }
                            }

                            Column {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modeCard.modelData.title
                                    font.family: Theme.fontSans
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: modeCard.isActive ? Theme.accent : Theme.textPrimary
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modeCard.modelData.subtitle
                                    font.family: Theme.fontSans
                                    font.pixelSize: 10
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            id: modeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: modeCard.available ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: displayWin.activateModeByIndex(modeCard.index)
                        }
                    }
                }
            }

            // INTERACTIVE EXTEND ARRANGEMENT CANVAS + CENTERED QUICK PRESETS
            Rectangle {
                id: arrangeCard
                visible: displayWin.showExtendPlacement
                Layout.fillWidth: true
                implicitHeight: arrangeCol.implicitHeight + 18
                radius: Theme.radiusMd
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                ColumnLayout {
                    id: arrangeCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 9
                    spacing: 8

                    // Header row: label + drag hint + centered Left/Right/Above/Below presets
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        MaterialIcon {
                            icon: "open_with"
                            size: 15
                            color: arrangeCanvas.dragIndex >= 0 ? Theme.accent : Theme.textSecondary
                        }

                        Text {
                            text: arrangeCanvas.dragIndex >= 0 && arrangeCanvas.dragHint !== ""
                                ? arrangeCanvas.dragHint
                                : "Arrange Displays"
                            font.family: Theme.fontSans
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: arrangeCanvas.dragIndex >= 0 ? Theme.accent : Theme.textPrimary
                        }

                        Text {
                            visible: arrangeCanvas.dragIndex < 0
                            text: "· Drag to position"
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            color: Theme.textMuted
                            elide: Text.ElideRight
                        }

                        Item { Layout.fillWidth: true }

                        Repeater {
                            model: displayWin.extendSides

                            Rectangle {
                                required property var modelData
                                readonly property bool activeSide: DisplayService.extendSide === modelData.id

                                implicitWidth: sideRow.implicitWidth + 14
                                height: 26
                                radius: Theme.radiusPill
                                color: activeSide
                                    ? Theme.accentSoft
                                    : (sideM.containsMouse ? Theme.glassTileHover : "transparent")
                                border.width: 1
                                border.color: activeSide
                                    ? Theme.accentBorder
                                    : (sideM.containsMouse ? Theme.glassBorder : "transparent")
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Row {
                                    id: sideRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    MaterialIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        icon: modelData.icon
                                        size: 12
                                        color: activeSide ? Theme.accent : Theme.textSecondary
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        font.weight: activeSide ? Font.DemiBold : Font.Medium
                                        color: activeSide ? Theme.accent : Theme.textPrimary
                                    }
                                }

                                MouseArea {
                                    id: sideM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DisplayService.setExtendSide(modelData.id)
                                }
                            }
                        }
                    }

                    // Draggable magnetic-snap monitor canvas
                    Rectangle {
                        id: arrangeCanvas
                        Layout.fillWidth: true
                        Layout.preferredHeight: 164
                        radius: Theme.radiusSm
                        color: Theme.inputBg
                        border.width: 1
                        border.color: dragIndex >= 0 ? Theme.accentBorder : Theme.glassBorder
                        clip: true

                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        property var nodes: []
                        property int dragIndex: -1
                        property string dragHint: ""
                        property var snapGuide: null // { orient: "h"|"v", pos: logicalCoord }

                        // Frozen viewport transform while dragging so non-dragged monitors stay stationary
                        property real frozenScale: 0.04
                        property real frozenOriginX: 0
                        property real frozenOriginY: 0

                        readonly property var liveMetrics: computeViewport(nodes, width, height)
                        readonly property real viewScale: dragIndex >= 0 ? frozenScale : liveMetrics.scale
                        readonly property real viewOriginX: dragIndex >= 0 ? frozenOriginX : liveMetrics.originX
                        readonly property real viewOriginY: dragIndex >= 0 ? frozenOriginY : liveMetrics.originY

                        function logicalDims(d) {
                            if (d && d.logicalWidth > 0 && d.logicalHeight > 0) {
                                return { w: Number(d.logicalWidth), h: Number(d.logicalHeight) };
                            }
                            let w = Number(d && d.width ? d.width : 1920);
                            let h = Number(d && d.height ? d.height : 1080);
                            const sc = Math.max(0.5, Number(d && d.scale ? d.scale : 1.0));
                            const tr = String(d && d.transform ? d.transform : "normal").toLowerCase();
                            if (tr === "90" || tr === "270" || tr === "flipped-90" || tr === "flipped-270") {
                                const tmp = w; w = h; h = tmp;
                            }
                            return { w: Math.max(1, Math.round(w / sc)), h: Math.max(1, Math.round(h / sc)) };
                        }

                        function buildCenteredFallback(list, side) {
                            if (!list || list.length === 0) return [];
                            const primary = list[0];
                            const exts = list.slice(1);
                            const pw = primary.lw, ph = primary.lh;
                            const out = list.map(n => Object.assign({}, n));
                            if (side === "right") {
                                let maxH = ph;
                                for (let i = 0; i < exts.length; i++) maxH = Math.max(maxH, exts[i].lh);
                                out[0].x = 0;
                                out[0].y = Math.round((maxH - ph) / 2);
                                let x = pw;
                                for (let i = 1; i < out.length; i++) {
                                    out[i].x = x;
                                    out[i].y = Math.round((maxH - out[i].lh) / 2);
                                    x += out[i].lw;
                                }
                            } else if (side === "left") {
                                let maxH = ph, totalEw = 0;
                                for (let i = 0; i < exts.length; i++) {
                                    maxH = Math.max(maxH, exts[i].lh);
                                    totalEw += exts[i].lw;
                                }
                                let x = 0;
                                for (let i = 1; i < out.length; i++) {
                                    out[i].x = x;
                                    out[i].y = Math.round((maxH - out[i].lh) / 2);
                                    x += out[i].lw;
                                }
                                out[0].x = totalEw;
                                out[0].y = Math.round((maxH - ph) / 2);
                            } else if (side === "above") {
                                let maxEh = 0, totalEw = 0;
                                for (let i = 0; i < exts.length; i++) {
                                    maxEh = Math.max(maxEh, exts[i].lh);
                                    totalEw += exts[i].lw;
                                }
                                const rowW = Math.max(pw, totalEw);
                                let x = Math.round((rowW - totalEw) / 2);
                                for (let i = 1; i < out.length; i++) {
                                    out[i].x = x;
                                    out[i].y = maxEh - out[i].lh;
                                    x += out[i].lw;
                                }
                                out[0].x = Math.round((rowW - pw) / 2);
                                out[0].y = maxEh;
                            } else {
                                let totalEw = 0;
                                for (let i = 0; i < exts.length; i++) totalEw += exts[i].lw;
                                const rowW = Math.max(pw, totalEw);
                                out[0].x = Math.round((rowW - pw) / 2);
                                out[0].y = 0;
                                let x = Math.round((rowW - totalEw) / 2);
                                for (let i = 1; i < out.length; i++) {
                                    out[i].x = x;
                                    out[i].y = ph;
                                    x += out[i].lw;
                                }
                            }
                            return out;
                        }

                        function syncFromService() {
                            if (dragIndex >= 0) return;
                            const src = DisplayService.displays || [];
                            if (src.length === 0) {
                                nodes = [];
                                return;
                            }
                            let built = [];
                            let overlappingOrInactive = false;
                            for (let i = 0; i < src.length; i++) {
                                const d = src[i];
                                const dims = logicalDims(d);
                                if (!d.enabled || (d.mirrorOf && d.mirrorOf !== "")) {
                                    overlappingOrInactive = true;
                                }
                                built.push({
                                    name: d.name,
                                    title: d.isBuiltin ? "Built-in" : (d.title || d.name),
                                    isBuiltin: !!d.isBuiltin,
                                    lw: dims.w,
                                    lh: dims.h,
                                    x: Number(d.posX || 0),
                                    y: Number(d.posY || 0),
                                    width: Number(d.width || 1920),
                                    height: Number(d.height || 1080),
                                    scale: Number(d.scale || 1.0)
                                });
                            }
                            // Detect stacked/overlapping monitors (e.g. previewing Extend while in Mirror/Off)
                            if (!overlappingOrInactive && built.length > 1) {
                                for (let i = 0; i < built.length && !overlappingOrInactive; i++) {
                                    for (let j = i + 1; j < built.length; j++) {
                                        const a = built[i], b = built[j];
                                        if (a.x < b.x + b.lw && a.x + a.lw > b.x && a.y < b.y + b.lh && a.y + a.lh > b.y) {
                                            overlappingOrInactive = true;
                                            break;
                                        }
                                    }
                                }
                            }
                            if (overlappingOrInactive) {
                                built = buildCenteredFallback(built, DisplayService.extendSide || "right");
                            }
                            nodes = built;
                        }

                        function computeViewport(list, cw, ch) {
                            if (!list || list.length === 0 || cw <= 0 || ch <= 0) {
                                return { scale: 0.04, originX: cw * 0.5, originY: ch * 0.5 };
                            }
                            let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
                            let maxW = 0, maxH = 0;
                            for (let i = 0; i < list.length; i++) {
                                const n = list[i];
                                minX = Math.min(minX, n.x);
                                minY = Math.min(minY, n.y);
                                maxX = Math.max(maxX, n.x + n.lw);
                                maxY = Math.max(maxY, n.y + n.lh);
                                maxW = Math.max(maxW, n.lw);
                                maxH = Math.max(maxH, n.lh);
                            }
                            const spanW = Math.max(1, maxX - minX);
                            const spanH = Math.max(1, maxY - minY);
                            // Reserve breathing space around the arrangement so monitors can be dragged
                            // freely to any side (above/below/left/right) without clipping.
                            const padLogicW = Math.max(spanW, maxW * 1.45);
                            const padLogicH = Math.max(spanH, maxH * 1.55);
                            const usableW = Math.max(80, cw - 36);
                            const usableH = Math.max(60, ch - 26);
                            const scale = Math.min(usableW / (padLogicW * 1.18), usableH / (padLogicH * 1.24), 0.068);
                            const cx = (minX + maxX) * 0.5;
                            const cy = (minY + maxY) * 0.5;
                            return {
                                scale: scale,
                                originX: cw * 0.5 - cx * scale,
                                originY: ch * 0.5 - cy * scale
                            };
                        }

                        function overlapsAny(dragIdx, cx, cy, aw, ah) {
                            for (let i = 0; i < nodes.length; i++) {
                                if (i === dragIdx) continue;
                                const o = nodes[i];
                                if (cx < o.x + o.lw && cx + aw > o.x && cy < o.y + o.lh && cy + ah > o.y) {
                                    return true;
                                }
                            }
                            return false;
                        }

                        function snapPosition(dragIdx, candX, candY) {
                            const me = nodes[dragIdx];
                            if (!me || nodes.length < 2) {
                                return { x: Math.round(candX), y: Math.round(candY), guide: null, hint: "" };
                            }
                            const aw = me.lw, ah = me.lh;
                            const alignTol = 95;
                            let best = null;

                            function tryCandidate(x, y, guide, sideName, alignName) {
                                const rx = Math.round(x);
                                const ry = Math.round(y);
                                if (overlapsAny(dragIdx, rx, ry, aw, ah)) return;
                                const dx = rx - candX;
                                const dy = ry - candY;
                                const dist2 = dx * dx + dy * dy;
                                if (!best || dist2 < best.dist2) {
                                    best = {
                                        x: rx,
                                        y: ry,
                                        dist2: dist2,
                                        guide: guide,
                                        hint: alignName ? (sideName + " · " + alignName) : sideName
                                    };
                                }
                            }

                            for (let i = 0; i < nodes.length; i++) {
                                if (i === dragIdx) continue;
                                const b = nodes[i];
                                const bx = b.x, by = b.y, bw = b.lw, bh = b.lh;
                                const minOvX = Math.min(200, Math.round(Math.min(aw, bw) * 0.28));
                                const minOvY = Math.min(180, Math.round(Math.min(ah, bh) * 0.28));

                                // Vertical slide along Left or Right edge of B
                                const clampY = Math.max(by - ah + minOvY, Math.min(by + bh - minOvY, candY));
                                let snapY = clampY;
                                let hGuide = null;
                                let vAlign = "";
                                const centerY = by + (bh - ah) * 0.5;
                                const bottomY = by + bh - ah;
                                if (Math.abs(clampY - centerY) <= alignTol) {
                                    snapY = centerY;
                                    hGuide = { orient: "h", pos: by + bh * 0.5 };
                                    vAlign = "Centered";
                                } else if (Math.abs(clampY - by) <= alignTol) {
                                    snapY = by;
                                    hGuide = { orient: "h", pos: by };
                                    vAlign = "Top-aligned";
                                } else if (Math.abs(clampY - bottomY) <= alignTol) {
                                    snapY = bottomY;
                                    hGuide = { orient: "h", pos: by + bh };
                                    vAlign = "Bottom-aligned";
                                }
                                tryCandidate(bx - aw, snapY, hGuide, "Left", vAlign);
                                tryCandidate(bx + bw, snapY, hGuide, "Right", vAlign);

                                // Horizontal slide along Top or Bottom edge of B
                                const clampX = Math.max(bx - aw + minOvX, Math.min(bx + bw - minOvX, candX));
                                let snapX = clampX;
                                let vGuide = null;
                                let hAlign = "";
                                const centerX = bx + (bw - aw) * 0.5;
                                const rightX = bx + bw - aw;
                                if (Math.abs(clampX - centerX) <= alignTol) {
                                    snapX = centerX;
                                    vGuide = { orient: "v", pos: bx + bw * 0.5 };
                                    hAlign = "Centered";
                                } else if (Math.abs(clampX - bx) <= alignTol) {
                                    snapX = bx;
                                    vGuide = { orient: "v", pos: bx };
                                    hAlign = "Left-aligned";
                                } else if (Math.abs(clampX - rightX) <= alignTol) {
                                    snapX = rightX;
                                    vGuide = { orient: "v", pos: bx + bw };
                                    hAlign = "Right-aligned";
                                }
                                tryCandidate(snapX, by - ah, vGuide, "Above", hAlign);
                                tryCandidate(snapX, by + bh, vGuide, "Below", hAlign);
                            }

                            if (!best) {
                                return { x: Math.round(me.x), y: Math.round(me.y), guide: null, hint: "" };
                            }
                            return best;
                        }

                        function commitDrag() {
                            if (dragIndex < 0 || nodes.length === 0) return;
                            let minX = Infinity, minY = Infinity;
                            for (let i = 0; i < nodes.length; i++) {
                                minX = Math.min(minX, nodes[i].x);
                                minY = Math.min(minY, nodes[i].y);
                            }
                            const normalized = [];
                            const posMap = {};
                            for (let i = 0; i < nodes.length; i++) {
                                const nx = Math.round(nodes[i].x - minX);
                                const ny = Math.round(nodes[i].y - minY);
                                normalized.push(Object.assign({}, nodes[i], { x: nx, y: ny }));
                                posMap[nodes[i].name] = [nx, ny];
                            }
                            nodes = normalized;
                            dragIndex = -1;
                            dragHint = "";
                            snapGuide = null;
                            DisplayService.setPositions(posMap);
                        }

                        Component.onCompleted: syncFromService()

                        Connections {
                            target: DisplayService
                            function onDisplaysChanged() { arrangeCanvas.syncFromService(); }
                            function onActiveModeChanged() { arrangeCanvas.syncFromService(); }
                            function onExtendSideChanged() { arrangeCanvas.syncFromService(); }
                        }

                        // Subtle architectural dot grid background
                        Canvas {
                            id: gridBg
                            anchors.fill: parent
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.clearRect(0, 0, width, height);
                                ctx.fillStyle = Theme.isLight ? "rgba(0,0,0,0.08)" : "rgba(255,255,255,0.08)";
                                const step = 16;
                                for (let gx = 10; gx < width; gx += step) {
                                    for (let gy = 10; gy < height; gy += step) {
                                        ctx.fillRect(gx, gy, 1.5, 1.5);
                                    }
                                }
                            }
                        }

                        // Live magnetic alignment guide line while dragging
                        Rectangle {
                            visible: arrangeCanvas.dragIndex >= 0 && arrangeCanvas.snapGuide !== null
                            x: (arrangeCanvas.snapGuide && arrangeCanvas.snapGuide.orient === "v")
                                ? Math.round(arrangeCanvas.viewOriginX + arrangeCanvas.snapGuide.pos * arrangeCanvas.viewScale)
                                : 0
                            y: (arrangeCanvas.snapGuide && arrangeCanvas.snapGuide.orient === "h")
                                ? Math.round(arrangeCanvas.viewOriginY + arrangeCanvas.snapGuide.pos * arrangeCanvas.viewScale)
                                : 0
                            width: (arrangeCanvas.snapGuide && arrangeCanvas.snapGuide.orient === "v") ? 1.5 : arrangeCanvas.width
                            height: (arrangeCanvas.snapGuide && arrangeCanvas.snapGuide.orient === "h") ? 1.5 : arrangeCanvas.height
                            color: Theme.accent
                            opacity: 0.55
                            z: 1
                        }

                        // Draggable proportional monitor tiles
                        Repeater {
                            model: arrangeCanvas.nodes.length

                            delegate: Rectangle {
                                id: monTile
                                required property int index
                                readonly property var node: arrangeCanvas.nodes[index] || { name: "", title: "", isBuiltin: false, lw: 1920, lh: 1080, x: 0, y: 0 }
                                readonly property bool isDragged: arrangeCanvas.dragIndex === index
                                readonly property bool isPrimary: node.name === DisplayService.primaryOutput

                                x: Math.round(arrangeCanvas.viewOriginX + node.x * arrangeCanvas.viewScale)
                                y: Math.round(arrangeCanvas.viewOriginY + node.y * arrangeCanvas.viewScale)
                                width: Math.max(46, Math.round(node.lw * arrangeCanvas.viewScale))
                                height: Math.max(30, Math.round(node.lh * arrangeCanvas.viewScale))
                                z: isDragged ? 10 : (isPrimary ? 4 : 3)
                                radius: 7
                                scale: isDragged ? 1.035 : 1.0

                                color: isDragged
                                    ? Theme.accentStrong
                                    : (isPrimary
                                        ? Theme.accentSoft
                                        : (tileDragM.containsMouse ? Theme.glassTileHover : Theme.glassTile))
                                border.width: (isDragged || isPrimary || tileDragM.containsMouse) ? 1.5 : 1
                                border.color: (isDragged || isPrimary)
                                    ? Theme.accent
                                    : (tileDragM.containsMouse ? Theme.accentBorder : Theme.glassBorderStrong)

                                Behavior on x { enabled: arrangeCanvas.dragIndex < 0; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                Behavior on y { enabled: arrangeCanvas.dragIndex < 0; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 120 } }

                                // Tiny simulated top bar strip at the top of each monitor
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.margins: 3
                                    height: 3
                                    radius: 1.5
                                    color: (monTile.isPrimary || monTile.isDragged) ? Theme.accent : Theme.textMuted
                                    opacity: (monTile.isPrimary || monTile.isDragged) ? 0.65 : 0.35
                                }

                                Column {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 2
                                    width: parent.width - 8
                                    spacing: 1

                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: monTile.node.name
                                        font.family: Theme.fontMono
                                        font.pixelSize: monTile.width >= 76 ? 11 : 9
                                        font.weight: Font.Bold
                                        color: (monTile.isPrimary || monTile.isDragged) ? Theme.accent : Theme.textPrimary
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: monTile.height >= 42
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: monTile.isDragged
                                            ? (monTile.node.x + ", " + monTile.node.y)
                                            : monTile.node.title
                                        font.family: monTile.isDragged ? Theme.fontMono : Theme.fontSans
                                        font.pixelSize: 9
                                        color: Theme.textSecondary
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    id: tileDragM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: monTile.isDragged ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                                    property real pressCanvasX: 0
                                    property real pressCanvasY: 0
                                    property real startNodeX: 0
                                    property real startNodeY: 0
                                    property bool didMove: false

                                    onPressed: mouse => {
                                        const pt = mapToItem(arrangeCanvas, mouse.x, mouse.y);
                                        pressCanvasX = pt.x;
                                        pressCanvasY = pt.y;
                                        startNodeX = monTile.node.x;
                                        startNodeY = monTile.node.y;
                                        didMove = false;
                                        arrangeCanvas.frozenScale = arrangeCanvas.liveMetrics.scale;
                                        arrangeCanvas.frozenOriginX = arrangeCanvas.liveMetrics.originX;
                                        arrangeCanvas.frozenOriginY = arrangeCanvas.liveMetrics.originY;
                                        arrangeCanvas.dragIndex = monTile.index;
                                        arrangeCanvas.dragHint = "Dragging " + monTile.node.name;
                                        arrangeCanvas.snapGuide = null;
                                    }

                                    onPositionChanged: mouse => {
                                        if (arrangeCanvas.dragIndex !== monTile.index) return;
                                        const pt = mapToItem(arrangeCanvas, mouse.x, mouse.y);
                                        const dxPx = pt.x - pressCanvasX;
                                        const dyPx = pt.y - pressCanvasY;
                                        if (!didMove && (Math.abs(dxPx) > 2 || Math.abs(dyPx) > 2)) {
                                            didMove = true;
                                        }
                                        if (!didMove) return;
                                        const sc = Math.max(0.005, arrangeCanvas.frozenScale);
                                        const candX = startNodeX + dxPx / sc;
                                        const candY = startNodeY + dyPx / sc;
                                        const snapped = arrangeCanvas.snapPosition(monTile.index, candX, candY);
                                        const updated = arrangeCanvas.nodes.slice();
                                        updated[monTile.index] = Object.assign({}, updated[monTile.index], {
                                            x: snapped.x,
                                            y: snapped.y
                                        });
                                        arrangeCanvas.nodes = updated;
                                        arrangeCanvas.snapGuide = snapped.guide;
                                        arrangeCanvas.dragHint = snapped.hint !== ""
                                            ? ("Snapped · " + snapped.hint)
                                            : ("Dragging " + monTile.node.name);
                                    }

                                    onReleased: {
                                        if (arrangeCanvas.dragIndex !== monTile.index) return;
                                        if (didMove) {
                                            arrangeCanvas.commitDrag();
                                        } else {
                                            arrangeCanvas.dragIndex = -1;
                                            arrangeCanvas.dragHint = "";
                                            arrangeCanvas.snapGuide = null;
                                        }
                                    }

                                    onCanceled: {
                                        if (arrangeCanvas.dragIndex === monTile.index) {
                                            arrangeCanvas.dragIndex = -1;
                                            arrangeCanvas.dragHint = "";
                                            arrangeCanvas.snapGuide = null;
                                            arrangeCanvas.syncFromService();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // CONNECTED DISPLAYS LIST (with per-output scale controls)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: displaysCol.implicitHeight + 16
                radius: Theme.radiusMd
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                ColumnLayout {
                    id: displaysCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 6

                    Repeater {
                        model: DisplayService.displays

                        Rectangle {
                            id: dispRow
                            required property var modelData
                            readonly property bool isMirrored: !!(modelData && modelData.mirrorOf && modelData.mirrorOf !== "")
                            readonly property bool canScale: !!(modelData && modelData.enabled && !isMirrored)

                            Layout.fillWidth: true
                            implicitHeight: 46
                            radius: Theme.radiusSm
                            color: Theme.inputBg
                            border.width: 1
                            border.color: Theme.glassBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    radius: 8
                                    color: dispRow.modelData.enabled ? Theme.accentSoft : Theme.glassTile
                                    border.width: 1
                                    border.color: dispRow.modelData.enabled ? Theme.accentBorder : Theme.glassBorder

                                    MaterialIcon {
                                        anchors.centerIn: parent
                                        icon: dispRow.modelData.isBuiltin ? "laptop_mac" : "desktop_windows"
                                        size: 16
                                        color: dispRow.modelData.enabled ? Theme.accent : Theme.textMuted
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: dispRow.modelData.title || dispRow.modelData.name
                                            font.family: Theme.fontSans
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: Theme.textPrimary
                                            elide: Text.ElideRight
                                            Layout.maximumWidth: 200
                                        }

                                        Rectangle {
                                            implicitWidth: connTxt.implicitWidth + 10
                                            height: 18
                                            radius: 5
                                            color: Theme.glassTile
                                            border.width: 1
                                            border.color: Theme.glassBorder

                                            Text {
                                                id: connTxt
                                                anchors.centerIn: parent
                                                text: dispRow.modelData.name
                                                font.family: Theme.fontMono
                                                font.pixelSize: 10
                                                color: Theme.textSecondary
                                            }
                                        }

                                        Rectangle {
                                            implicitWidth: stTxt.implicitWidth + 10
                                            height: 18
                                            radius: Theme.radiusPill
                                            color: dispRow.isMirrored
                                                ? Theme.accentSoft
                                                : (dispRow.modelData.enabled ? Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.16) : Theme.glassTile)

                                            Text {
                                                id: stTxt
                                                anchors.centerIn: parent
                                                text: displayWin.displayStatusLabel(dispRow.modelData)
                                                font.family: Theme.fontSans
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                                color: dispRow.isMirrored
                                                    ? Theme.accent
                                                    : (dispRow.modelData.enabled ? Theme.green : Theme.textMuted)
                                            }
                                        }

                                        Item { Layout.fillWidth: true }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: dispRow.modelData.width + " × " + dispRow.modelData.height
                                            + " · " + Math.round(dispRow.modelData.refresh || 60) + " Hz"
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        color: Theme.textSecondary
                                        elide: Text.ElideRight
                                    }
                                }

                                // Per-display scale stepper (- 1.25× +)
                                Row {
                                    spacing: 4
                                    opacity: dispRow.canScale ? 1.0 : 0.4

                                    Rectangle {
                                        width: 24
                                        height: 24
                                        radius: 7
                                        color: minusM.containsMouse && dispRow.canScale ? Theme.glassTileHover : Theme.glassTile
                                        border.width: 1
                                        border.color: Theme.glassBorder

                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            icon: "remove"
                                            size: 13
                                            color: Theme.textPrimary
                                        }

                                        MouseArea {
                                            id: minusM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            enabled: dispRow.canScale && !DisplayService.busy
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: displayWin.stepScale(dispRow.modelData, -1)
                                        }
                                    }

                                    Rectangle {
                                        width: 48
                                        height: 24
                                        radius: 7
                                        color: Theme.glassTile
                                        border.width: 1
                                        border.color: Theme.glassBorder

                                        Text {
                                            anchors.centerIn: parent
                                            text: displayWin.formatScale(dispRow.modelData.scale)
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            color: Theme.textPrimary
                                        }
                                    }

                                    Rectangle {
                                        width: 24
                                        height: 24
                                        radius: 7
                                        color: plusM.containsMouse && dispRow.canScale ? Theme.glassTileHover : Theme.glassTile
                                        border.width: 1
                                        border.color: Theme.glassBorder

                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            icon: "add"
                                            size: 13
                                            color: Theme.textPrimary
                                        }

                                        MouseArea {
                                            id: plusM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            enabled: dispRow.canScale && !DisplayService.busy
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: displayWin.stepScale(dispRow.modelData, 1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Optional transient error notice
            Rectangle {
                visible: DisplayService.errorMessage !== ""
                Layout.fillWidth: true
                implicitHeight: 32
                radius: Theme.radiusSm
                color: Theme.dangerSoft
                border.width: 1
                border.color: Theme.dangerBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    MaterialIcon {
                        icon: "error_outline"
                        size: 15
                        color: Theme.red
                    }

                    Text {
                        Layout.fillWidth: true
                        text: DisplayService.errorMessage
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        color: Theme.red
                        elide: Text.ElideRight
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
            }

            // FOOTER
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    Layout.fillWidth: true
                    text: DisplayService.hasExternal
                        ? "1–4 Switch   ·   ←→ Select   ·   ↵ Apply   ·   Esc Close"
                        : "Super+P Toggle   ·   Esc Close"
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    color: Theme.textMuted
                    elide: Text.ElideRight
                }

                Rectangle {
                    implicitWidth: Math.max(82, doneTxt.implicitWidth + 28)
                    Layout.preferredHeight: 34
                    radius: Theme.radiusSm
                    color: doneM.containsMouse ? Theme.accentStrong : Theme.accentSoft
                    border.width: 1
                    border.color: Theme.accentBorder
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: doneTxt
                        anchors.centerIn: parent
                        text: "Done"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.accent
                    }

                    MouseArea {
                        id: doneM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.closePopovers()
                    }
                }
            }
        }
    }
}
