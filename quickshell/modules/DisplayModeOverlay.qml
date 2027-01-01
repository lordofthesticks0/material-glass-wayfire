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

            // EXTEND PLACEMENT SELECTOR (visible when external display connected & Extend active/selected)
            Rectangle {
                visible: displayWin.showExtendPlacement
                Layout.fillWidth: true
                implicitHeight: 42
                radius: Theme.radiusMd
                color: Theme.glassTile
                border.width: 1
                border.color: Theme.glassBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8

                    MaterialIcon {
                        icon: "open_with"
                        size: 16
                        color: Theme.textSecondary
                    }

                    Text {
                        text: "External Placement"
                        font.family: Theme.fontSans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }

                    Item { Layout.fillWidth: true }

                    Repeater {
                        model: displayWin.extendSides

                        Rectangle {
                            required property var modelData
                            readonly property bool activeSide: DisplayService.extendSide === modelData.id

                            implicitWidth: sideRow.implicitWidth + 16
                            height: 28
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
                                    size: 13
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
