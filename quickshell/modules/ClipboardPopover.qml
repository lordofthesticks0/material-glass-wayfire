import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../services"
import "../components"

Item {
    id: clipWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "clipboard"

    property string query: ""
    property int selectedIndex: 0
    property var entries: []
    property bool loading: false

    readonly property string cacheDir: ShellState.homeDir + "/.cache/material-glass/cliphist"

    function onOpened() {
        query = "";
        selectedIndex = 0;
        loadEntries();
        focusDelay.restart();
    }

    Component.onCompleted: {
        if (visible) onOpened();
    }

    onVisibleChanged: {
        if (visible) onOpened();
    }

    Timer {
        id: focusDelay
        interval: 25
        onTriggered: if (clipWin.visible) searchInput.forceActiveFocus()
    }

    readonly property var filteredItems: {
        const q = query.trim().toLowerCase();
        if (q === "") return entries;
        const out = [];
        for (let i = 0; i < entries.length; i++) {
            const item = entries[i];
            const hay = ((item.preview || "") + " " + (item.meta || "") + (item.isImage ? " image screenshot picture" : "")).toLowerCase();
            if (hay.indexOf(q) !== -1) out.push(item);
        }
        return out;
    }

    onFilteredItemsChanged: {
        if (filteredItems.length === 0) {
            selectedIndex = 0;
        } else if (selectedIndex >= filteredItems.length) {
            selectedIndex = filteredItems.length - 1;
        }
    }

    function loadEntries() {
        loading = true;
        if (loaderProc.running) loaderProc.running = false;
        loaderProc.running = true;
    }

    function copyItem(item) {
        if (!item || !item.id) return;
        Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "_", String(item.id)]);
        ShellState.closePopovers();
    }

    function copySelected() {
        if (filteredItems.length === 0) return;
        const idx = Math.max(0, Math.min(filteredItems.length - 1, selectedIndex));
        copyItem(filteredItems[idx]);
    }

    function deleteItem(item) {
        if (!item || !item.id) return;
        const targetId = String(item.id);
        const next = entries.filter(e => String(e.id) !== targetId);
        entries = next;
        Quickshell.execDetached([
            "sh", "-c",
            "printf '%s\\n' \"$1\" | cliphist delete; [ -n \"$2\" ] && rm -f \"$2\" || true",
            "_", String(item.raw || ""), String(item.thumbPath || "")
        ]);
    }

    function deleteSelected() {
        if (filteredItems.length === 0) return;
        const idx = Math.max(0, Math.min(filteredItems.length - 1, selectedIndex));
        deleteItem(filteredItems[idx]);
    }

    function wipeAll() {
        entries = [];
        selectedIndex = 0;
        Quickshell.execDetached([
            "sh", "-c",
            "cliphist wipe; rm -rf \"$1\"",
            "_", cacheDir
        ]);
    }

    Process {
        id: loaderProc
        running: false
        command: [
            "python3", "-c",
            "import json, os, re, subprocess, sys\n" +
            "cache_dir = sys.argv[1]\n" +
            "os.makedirs(cache_dir, exist_ok=True)\n" +
            "try:\n" +
            "    res = subprocess.run(['cliphist', '-preview-width', '160', 'list'], capture_output=True, text=True, timeout=4)\n" +
            "    lines = res.stdout.splitlines() if res.returncode == 0 else []\n" +
            "except Exception:\n" +
            "    lines = []\n" +
            "img_re = re.compile(r'^\\[\\[\\s*binary data\\s+(.+?)\\s+(png|jpe?g|webp|bmp|gif)(?:\\s+(\\d+x\\d+))?\\s*\\]\\]$', re.I)\n" +
            "bin_re = re.compile(r'^\\[\\[\\s*binary data\\s+(.+?)\\s*\\]\\]$', re.I)\n" +
            "items = []\n" +
            "keep_files = set()\n" +
            "img_decoded = 0\n" +
            "for line in lines[:100]:\n" +
            "    if '\\t' not in line:\n" +
            "        continue\n" +
            "    cid, preview = line.split('\\t', 1)\n" +
            "    cid = cid.strip()\n" +
            "    m = img_re.match(preview.strip())\n" +
            "    if m:\n" +
            "        size_str, fmt, dims = m.group(1), m.group(2).lower(), m.group(3) or ''\n" +
            "        ext = 'jpg' if fmt == 'jpeg' else fmt\n" +
            "        fname = f'{cid}.{ext}'\n" +
            "        fpath = os.path.join(cache_dir, fname)\n" +
            "        thumb = ''\n" +
            "        if img_decoded < 24:\n" +
            "            if not os.path.isfile(fpath) or os.path.getsize(fpath) == 0:\n" +
            "                try:\n" +
            "                    dec = subprocess.run(['cliphist', 'decode', cid], capture_output=True, timeout=3)\n" +
            "                    if dec.returncode == 0 and dec.stdout:\n" +
            "                        tmp = fpath + '.tmp'\n" +
            "                        with open(tmp, 'wb') as f:\n" +
            "                            f.write(dec.stdout)\n" +
            "                        os.replace(tmp, fpath)\n" +
            "                except Exception:\n" +
            "                    pass\n" +
            "            if os.path.isfile(fpath) and os.path.getsize(fpath) > 0:\n" +
            "                thumb = fpath\n" +
            "                keep_files.add(fname)\n" +
            "                img_decoded += 1\n" +
            "        parts = [fmt.upper()]\n" +
            "        if dims:\n" +
            "            parts.append(dims.replace('x', '\\u00d7'))\n" +
            "        parts.append(size_str)\n" +
            "        items.append({'id': cid, 'raw': line, 'preview': preview, 'isImage': True, 'isBinary': True, 'meta': ' · '.join(parts), 'thumbPath': thumb})\n" +
            "    else:\n" +
            "        bm = bin_re.match(preview.strip())\n" +
            "        items.append({'id': cid, 'raw': line, 'preview': preview, 'isImage': False, 'isBinary': bool(bm), 'meta': bm.group(1) if bm else '', 'thumbPath': ''})\n" +
            "try:\n" +
            "    for f in os.listdir(cache_dir):\n" +
            "        if f not in keep_files:\n" +
            "            try:\n" +
            "                os.remove(os.path.join(cache_dir, f))\n" +
            "            except OSError:\n" +
            "                pass\n" +
            "except OSError:\n" +
            "    pass\n" +
            "print(json.dumps(items))",
            clipWin.cacheDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                clipWin.loading = false;
                const raw = text.trim();
                if (raw.length === 0) {
                    clipWin.entries = [];
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (Array.isArray(parsed)) clipWin.entries = parsed;
                } catch (e) {
                    clipWin.entries = [];
                }
            }
        }
    }

    // Subtle dim scrim matching SpotlightOverlay
    Rectangle {
        anchors.fill: parent
        color: Theme.scrimBg
        opacity: clipWin.revealed ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    GlassCard {
        id: modal
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(parent.height * 0.14)
        width: Math.min(540, parent.width - 40)
        height: Math.min(540, Math.max(260, parent.height - Math.round(parent.height * 0.14) - 88))
        radius: 22
        elevated: true
        borderAlpha: 0.26
        backdrop: clipWin.backdrop
        opacity: clipWin.revealed ? 1.0 : 0.0
        scale: clipWin.revealed ? 1.0 : 0.96
        transformOrigin: Item.Top

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutBack } }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            // HEADER / SEARCH BAR
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                MaterialIcon {
                    icon: "content_paste"
                    size: 21
                    color: Theme.accent
                    Layout.leftMargin: 6
                }

                TextInput {
                    id: searchInput
                    Layout.fillWidth: true
                    height: 36
                    verticalAlignment: TextInput.AlignVCenter
                    text: clipWin.query
                    color: Theme.textPrimary
                    selectionColor: Theme.accentStrong
                    selectedTextColor: Theme.textPrimary
                    font.family: Theme.fontSans
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    clip: true

                    onTextChanged: {
                        clipWin.query = text;
                        clipWin.selectedIndex = 0;
                    }

                    Keys.onEscapePressed: ShellState.closePopovers()
                    Keys.onReturnPressed: clipWin.copySelected()
                    Keys.onEnterPressed: clipWin.copySelected()
                    Keys.onDownPressed: {
                        if (clipWin.filteredItems.length > 0) {
                            clipWin.selectedIndex = (clipWin.selectedIndex + 1) % clipWin.filteredItems.length;
                            clipList.positionViewAtIndex(clipWin.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onUpPressed: {
                        if (clipWin.filteredItems.length > 0) {
                            clipWin.selectedIndex = (clipWin.selectedIndex - 1 + clipWin.filteredItems.length) % clipWin.filteredItems.length;
                            clipList.positionViewAtIndex(clipWin.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onDeletePressed: event => {
                        if (searchInput.text === "" || (event.modifiers & Qt.ShiftModifier)) {
                            clipWin.deleteSelected();
                            event.accepted = true;
                        }
                    }

                    Text {
                        visible: searchInput.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Search clipboard history..."
                        font.family: Theme.fontSans
                        font.pixelSize: 15
                        color: Theme.textMuted
                    }
                }

                // Clear search button
                Rectangle {
                    visible: clipWin.query !== ""
                    width: 24
                    height: 24
                    radius: 12
                    color: clearSearchM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    MaterialIcon { anchors.centerIn: parent; icon: "close"; size: 14; color: Theme.textSecondary }
                    MouseArea {
                        id: clearSearchM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: searchInput.text = ""
                    }
                }

                // Item count badge
                Rectangle {
                    visible: clipWin.entries.length > 0
                    implicitWidth: countTxt.implicitWidth + 14
                    Layout.preferredHeight: 24
                    radius: Theme.radiusPill
                    color: Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder

                    Text {
                        id: countTxt
                        anchors.centerIn: parent
                        text: clipWin.query.trim() !== ""
                            ? (clipWin.filteredItems.length + " / " + clipWin.entries.length)
                            : String(clipWin.entries.length)
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        color: Theme.textSecondary
                    }
                }

                // Wipe All button
                Rectangle {
                    visible: clipWin.entries.length > 0
                    implicitWidth: wipeRow.implicitWidth + 14
                    Layout.preferredHeight: 24
                    radius: Theme.radiusPill
                    color: wipeM.containsMouse ? Theme.dangerHover : Theme.glassTile
                    border.width: 1
                    border.color: wipeM.containsMouse ? Theme.dangerBorder : Theme.glassBorder

                    Row {
                        id: wipeRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            icon: "delete_sweep"
                            size: 13
                            color: wipeM.containsMouse ? Theme.red : Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "Clear"
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: wipeM.containsMouse ? Theme.red : Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: wipeM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: clipWin.wipeAll()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
            }

            // CLIPBOARD ENTRIES LIST / EMPTY STATES
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Empty or No Match State
                Column {
                    visible: !clipWin.loading && clipWin.filteredItems.length === 0
                    anchors.centerIn: parent
                    spacing: 8

                    MaterialIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: clipWin.entries.length === 0 ? "content_paste_off" : "search_off"
                        size: 38
                        color: Theme.textMuted
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: clipWin.entries.length === 0 ? "Clipboard History is Empty" : "No Matching Entries"
                        font.family: Theme.fontSans
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }
                }

                ListView {
                    id: clipList
                    visible: clipWin.filteredItems.length > 0
                    anchors.fill: parent
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: clipWin.filteredItems

                    delegate: Rectangle {
                        id: clipRow
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: index === clipWin.selectedIndex
                        readonly property bool hasThumb: modelData.isImage && modelData.thumbPath !== ""

                        width: ListView.view.width
                        height: hasThumb ? 68 : Math.max(46, Math.min(64, textPreview.implicitHeight + 22))
                        radius: Theme.radiusSm
                        color: isSelected ? Theme.accentSoft : (rowM.containsMouse ? Theme.glassTileHover : Theme.glassTile)
                        border.width: 1
                        border.color: isSelected ? Theme.accentBorder : Theme.glassBorder

                        MouseArea {
                            id: rowM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: clipWin.selectedIndex = clipRow.index
                            onClicked: clipWin.copyItem(clipRow.modelData)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 12

                            // Image Thumbnail Preview (when binary image)
                            ClippingRectangle {
                                visible: clipRow.hasThumb
                                Layout.preferredWidth: 88
                                Layout.preferredHeight: 50
                                radius: Theme.radiusXs
                                color: Theme.inputBg
                                border.width: 1
                                border.color: Theme.glassBorderStrong

                                Image {
                                    anchors.fill: parent
                                    source: clipRow.hasThumb ? ("file://" + clipRow.modelData.thumbPath) : ""
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    smooth: true
                                    sourceSize.height: 100
                                }
                            }

                            // Non-image Type Icon Badge
                            Rectangle {
                                visible: !clipRow.hasThumb
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: Theme.radiusXs
                                color: clipRow.isSelected ? Theme.accentStrong : Theme.inputBg

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: clipRow.modelData.isImage ? "image" : (clipRow.modelData.isBinary ? "data_object" : "notes")
                                    size: 16
                                    color: clipRow.isSelected ? Theme.accent : Theme.textSecondary
                                }
                            }

                            // Text / Metadata Body
                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    id: textPreview
                                    width: parent.width
                                    text: clipRow.modelData.isImage
                                        ? "Image"
                                        : (clipRow.modelData.isBinary ? "Binary Data" : (clipRow.modelData.preview || ""))
                                    font.family: Theme.fontSans
                                    font.pixelSize: 13
                                    font.weight: clipRow.modelData.isImage ? Font.DemiBold : Font.Normal
                                    color: Theme.textPrimary
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: (clipRow.modelData.meta || "") !== ""
                                    width: parent.width
                                    text: clipRow.modelData.meta || ""
                                    font.family: Theme.fontMono
                                    font.pixelSize: 11
                                    color: Theme.textSecondary
                                    elide: Text.ElideRight
                                }
                            }

                            // Per-entry Delete Button
                            Rectangle {
                                visible: clipRow.isSelected || rowM.containsMouse
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                radius: 13
                                color: delM.containsMouse ? Theme.dangerSoft : "transparent"

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: "delete_outline"
                                    size: 15
                                    color: delM.containsMouse ? Theme.red : Theme.textMuted
                                }

                                MouseArea {
                                    id: delM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        mouse.accepted = true;
                                        clipWin.deleteItem(clipRow.modelData);
                                    }
                                }
                            }

                            Text {
                                visible: clipRow.isSelected
                                text: "↵"
                                font.family: Theme.fontMono
                                font.pixelSize: 13
                                color: Theme.accent
                            }
                        }
                    }
                }
            }

            // FOOTER KEYBOARD HINTS
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.glassBorder
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: "↵ Copy   ·   ↑↓ Navigate   ·   Del Remove   ·   Esc Close"
                    font.family: Theme.fontSans
                    font.pixelSize: 11
                    color: Theme.textMuted
                    Layout.fillWidth: true
                }

                Text {
                    text: "Super+V"
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    color: Theme.textMuted
                }
            }
        }
    }
}
