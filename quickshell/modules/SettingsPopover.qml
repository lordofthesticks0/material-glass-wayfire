import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../services"
import "../components"

Item {
    id: settingsWin

    required property var backdrop
    required property bool revealed

    visible: ShellState.activePopover === "settings" || card.opacity > 0.004

    // Active category tab: "general", "glass", "wayfire", "lock"
    property string activeTab: "general"
    // Active Liquid Glass global mode profile: "dark" | "light"
    property string glassMode: Theme.effectiveMode
    // Active wallpaper editor target mode: "dark" | "light"
    property string wpEditMode: Theme.effectiveMode
    // Remembers last specific allowed-players list when toggling to "All Apps"
    property var _lastAllowedPlayers: ["Aeri"]

    readonly property var _mediaPlayerChips: {
        const running = SystemService.availableMediaPlayers || [];
        const allowed = Array.isArray(ShellConfig.mediaAllowedPlayers) ? ShellConfig.mediaAllowedPlayers : [];
        const isFiltered = allowed.length > 0;
        const chips = [];
        const matchedAllowed = {};

        for (let i = 0; i < running.length; i++) {
            const p = running[i];
            const keys = [
                SystemService._normPlayerKey(p.identity),
                SystemService._normPlayerKey(p.desktopEntry),
                SystemService._normPlayerKey(p.busBase),
                SystemService._normPlayerKey(p.label)
            ];
            let matchedIdx = -1;
            for (let j = 0; j < allowed.length; j++) {
                const tok = SystemService._normPlayerKey(allowed[j]);
                if (tok !== "" && keys.indexOf(tok) !== -1) {
                    matchedIdx = j;
                    matchedAllowed[j] = true;
                    break;
                }
            }
            chips.push({
                label: p.label,
                token: p.identity || p.desktopEntry || p.busBase || p.label,
                running: true,
                isPlaying: !!p.isPlaying,
                selected: isFiltered ? (matchedIdx >= 0) : false,
                keys: keys
            });
        }

        for (let j = 0; j < allowed.length; j++) {
            if (matchedAllowed[j]) continue;
            const tok = String(allowed[j] || "").trim();
            if (tok === "") continue;
            chips.push({
                label: tok,
                token: tok,
                running: false,
                isPlaying: false,
                selected: true,
                keys: [SystemService._normPlayerKey(tok)]
            });
        }
        return chips;
    }

    function _toggleAllowedPlayerChip(chip) {
        if (!chip) return;
        const cur = Array.isArray(ShellConfig.mediaAllowedPlayers) ? ShellConfig.mediaAllowedPlayers.slice() : [];
        if (cur.length === 0) {
            // In "All Apps" mode, clicking a player narrows immediately to that app
            _lastAllowedPlayers = [chip.token];
            ShellConfig.setSetting("mediaAllowedPlayers", [chip.token]);
            return;
        }
        const keys = chip.keys || [SystemService._normPlayerKey(chip.token)];
        const next = cur.filter(item => keys.indexOf(SystemService._normPlayerKey(item)) === -1);
        if (next.length === cur.length) {
            next.push(chip.token);
        }
        if (next.length > 0) _lastAllowedPlayers = next.slice();
        ShellConfig.setSetting("mediaAllowedPlayers", next);
    }

    function _basename(p) {
        if (!p || p === "") return "None";
        const idx = p.lastIndexOf("/");
        return idx >= 0 ? p.slice(idx + 1) : p;
    }

    // Loaded Wayfire INI & Hyprlock config values (live-synced on open & write)
    property var wfConfig: ({
        "decoration.title_height": 34,
        "decoration.border_size": 2,
        "decoration.font": "Adwaita Sans",
        "decoration.button_order": "minimize maximize close",
        "decoration.active_color": "#161923f2",
        "decoration.inactive_color": "#10121ae6",
        "decoration.font_color": "#f4f6fbff",
        "blur.kawase_offset": 2.0,
        "blur.kawase_degrade": 2,
        "blur.kawase_iterations": 3,
        "blur.saturation": 1.18,
        "animate.open_animation": "mg_open",
        "animate.close_animation": "mg_close",
        "animate.minimize_animation": "mg_minimize",
        "animate.duration_ms": 260,
        "animate.fade_duration_ms": 180,
        "output.scale": 1.25,
        "expo.offset": 16,
        "expo.inactive_brightness": 0.72,
        "scale.spacing": 44,
        "scale.outer_margin": 48,
        "scale.inactive_alpha": 0.85,
        "scale.include_minimized": true,
        "vswitch.gap": 24,
        "vswitch.wraparound": false,
        "mg-switcher.overlay_delay_ms": 150,
        "mg-switcher.include_minimized": true,
        "mg-switcher.all_workspaces": false,
        "idle.screensaver_timeout": 300,
        "idle.dpms_timeout": 600,
        "input.tap_to_click": true,
        "input.tap_and_drag": true,
        "input.natural_scroll": true,
        "input.mouse_natural_scroll": false,
        "input.disable_touchpad_while_typing": true,
        "input.gesture_sensitivity": 1.15,
        "input.touchpad_scroll_speed": 1.0,
        "input.cursor_size": 24,
        "input.kb_repeat_delay": 320,
        "input.kb_repeat_rate": 38
    })

    property var hlConfig: ({
        "general.grace": 2,
        "general.hide_cursor": false,
        "general.no_fade_in": false,
        "background.blur_passes": 4,
        "background.blur_size": 7,
        "background.noise": 0.012,
        "background.contrast": 0.92,
        "background.brightness": 0.72,
        "background.vibrancy": 0.22,
        "input-field.rounding": 21,
        "input-field.outline_thickness": 1,
        "input-field.dots_size": 0.24,
        "input-field.dots_spacing": 0.26,
        "input-field.fade_on_empty": false
    })

    property int externalRev: 0
    property var _pendingWfEdits: ({})
    property var _pendingHlEdits: ({})

    onVisibleChanged: {
        if (visible) {
            glassMode = Theme.effectiveMode;
            wpEditMode = Theme.effectiveMode;
            loadExternalConfigs();
            card.forceActiveFocus();
        }
    }

    function loadExternalConfigs() {
        extLoader.running = true;
    }

    function setWf(section, key, rawValue, stateKey, stateVal) {
        const next = Object.assign({}, wfConfig);
        next[stateKey] = stateVal;
        wfConfig = next;
        externalRev += 1;

        const edits = Object.assign({}, _pendingWfEdits);
        edits[section + "::" + key] = String(rawValue);
        _pendingWfEdits = edits;
        wfSaveTimer.restart();
    }

    function setHl(block, key, rawValue, stateKey, stateVal) {
        const next = Object.assign({}, hlConfig);
        next[stateKey] = stateVal;
        hlConfig = next;
        externalRev += 1;

        const edits = Object.assign({}, _pendingHlEdits);
        edits[block + "::" + key] = String(rawValue);
        _pendingHlEdits = edits;
        hlSaveTimer.restart();
    }

    function _glassVal(key, fallback) {
        const _r = GlassConfig.revision;
        return GlassConfig.valForMode(glassMode, key, fallback);
    }

    function _glassTint() {
        const _r = GlassConfig.revision;
        return GlassConfig.rawTintForMode(glassMode);
    }

    function _glassHasOverride(key) {
        const _r = GlassConfig.revision;
        return GlassConfig.hasOverride(glassMode, key);
    }

    function _glassOverrideCount() {
        const _r = GlassConfig.revision;
        return GlassConfig.overrideCount(glassMode);
    }

    function _setGlass(key, v) {
        GlassConfig.setParam(key, v, glassMode);
    }

    function _setGlassTint(ch, v) {
        GlassConfig.setTintParam(ch, v, glassMode);
    }

    function _clearGlassOverride(key) {
        GlassConfig.clearOverride(glassMode, key);
    }

    function _clearAllGlassOverrides() {
        GlassConfig.clearAllOverrides(glassMode);
    }

    // Loader for ~/.config/wayfire.ini & ~/.config/hypr/hyprlock.conf
    Process {
        id: extLoader
        command: ["python3", "-c",
            "import os, re, json\n" +
            "out = {'wf': {}, 'hl': {}}\n" +
            "wf_p = os.path.expanduser('~/.config/wayfire.ini')\n" +
            "if os.path.isfile(wf_p):\n" +
            "  sec = ''\n" +
            "  for line in open(wf_p, encoding='utf-8'):\n" +
            "    s = line.strip()\n" +
            "    if not s or s.startswith('#'): continue\n" +
            "    m = re.match(r'^\\[(.+)\\]$', s)\n" +
            "    if m: sec = m.group(1).strip(); continue\n" +
            "    if '=' in s and sec:\n" +
            "      k, v = s.split('=', 1)\n" +
            "      k, v = k.strip(), v.strip()\n" +
            "      if sec.startswith('output:'): out['wf']['output.' + k] = v\n" +
            "      else: out['wf'][sec + '.' + k] = v\n" +
            "hl_p = os.path.expanduser('~/.config/hypr/hyprlock.conf')\n" +
            "if os.path.isfile(hl_p):\n" +
            "  blk = ''\n" +
            "  for line in open(hl_p, encoding='utf-8'):\n" +
            "    s = line.strip()\n" +
            "    if not s or s.startswith('#'): continue\n" +
            "    if s.endswith('{'): blk = s[:-1].strip(); continue\n" +
            "    if s == '}': blk = ''; continue\n" +
            "    if '=' in s and blk in ('general', 'background', 'input-field'):\n" +
            "      k, v = s.split('=', 1)\n" +
            "      out['hl'][blk + '.' + k.strip()] = v.strip()\n" +
            "print(json.dumps(out))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text.trim());
                    const wf = parsed.wf || {};
                    const hl = parsed.hl || {};
                    const num = (v, fb) => { const n = parseFloat(v); return isFinite(n) ? n : fb; };
                    const intv = (v, fb) => { const n = parseInt(v); return isFinite(n) ? n : fb; };
                    const boolv = (v, fb) => v === "true" ? true : (v === "false" ? false : fb);
                    const colv = (v, fb) => v ? String(v).replace(/^\\#/, "#") : fb;
                    const durv = (v, fb) => {
                        if (!v) return fb;
                        const m = String(v).match(/(\d+)/);
                        return m ? parseInt(m[1]) : fb;
                    };

                    const nextWf = Object.assign({}, settingsWin.wfConfig);
                    nextWf["decoration.title_height"] = intv(wf["decoration.title_height"], nextWf["decoration.title_height"]);
                    nextWf["decoration.border_size"] = intv(wf["decoration.border_size"], nextWf["decoration.border_size"]);
                    if (wf["decoration.font"]) nextWf["decoration.font"] = wf["decoration.font"];
                    if (wf["decoration.button_order"]) nextWf["decoration.button_order"] = wf["decoration.button_order"];
                    nextWf["decoration.active_color"] = colv(wf["decoration.active_color"], nextWf["decoration.active_color"]);
                    nextWf["decoration.inactive_color"] = colv(wf["decoration.inactive_color"], nextWf["decoration.inactive_color"]);
                    nextWf["decoration.font_color"] = colv(wf["decoration.font_color"], nextWf["decoration.font_color"]);

                    nextWf["blur.kawase_offset"] = num(wf["blur.kawase_offset"], nextWf["blur.kawase_offset"]);
                    nextWf["blur.kawase_degrade"] = intv(wf["blur.kawase_degrade"], nextWf["blur.kawase_degrade"]);
                    nextWf["blur.kawase_iterations"] = intv(wf["blur.kawase_iterations"], nextWf["blur.kawase_iterations"]);
                    nextWf["blur.saturation"] = num(wf["blur.saturation"], nextWf["blur.saturation"]);

                    if (wf["animate.open_animation"]) nextWf["animate.open_animation"] = wf["animate.open_animation"];
                    if (wf["animate.close_animation"]) nextWf["animate.close_animation"] = wf["animate.close_animation"];
                    if (wf["animate.minimize_animation"]) nextWf["animate.minimize_animation"] = wf["animate.minimize_animation"];
                    nextWf["animate.duration_ms"] = durv(wf["animate.duration"], nextWf["animate.duration_ms"]);
                    nextWf["animate.fade_duration_ms"] = durv(wf["animate.fade_duration"], nextWf["animate.fade_duration_ms"]);

                    nextWf["output.scale"] = num(wf["output.scale"], nextWf["output.scale"]);
                    nextWf["expo.offset"] = intv(wf["expo.offset"], nextWf["expo.offset"]);
                    nextWf["expo.inactive_brightness"] = num(wf["expo.inactive_brightness"], nextWf["expo.inactive_brightness"]);
                    nextWf["scale.spacing"] = intv(wf["scale.spacing"], nextWf["scale.spacing"]);
                    nextWf["scale.outer_margin"] = intv(wf["scale.outer_margin"], nextWf["scale.outer_margin"]);
                    nextWf["scale.inactive_alpha"] = num(wf["scale.inactive_alpha"], nextWf["scale.inactive_alpha"]);
                    nextWf["scale.include_minimized"] = boolv(wf["scale.include_minimized"], nextWf["scale.include_minimized"]);
                    nextWf["vswitch.gap"] = intv(wf["vswitch.gap"], nextWf["vswitch.gap"]);
                    nextWf["vswitch.wraparound"] = boolv(wf["vswitch.wraparound"], nextWf["vswitch.wraparound"]);
                    nextWf["mg-switcher.overlay_delay_ms"] = intv(wf["mg-switcher.overlay_delay_ms"], nextWf["mg-switcher.overlay_delay_ms"]);
                    nextWf["mg-switcher.include_minimized"] = boolv(wf["mg-switcher.include_minimized"], nextWf["mg-switcher.include_minimized"]);
                    nextWf["mg-switcher.all_workspaces"] = boolv(wf["mg-switcher.all_workspaces"], nextWf["mg-switcher.all_workspaces"]);
                    nextWf["idle.screensaver_timeout"] = intv(wf["idle.screensaver_timeout"], nextWf["idle.screensaver_timeout"]);
                    nextWf["idle.dpms_timeout"] = intv(wf["idle.dpms_timeout"], nextWf["idle.dpms_timeout"]);

                    nextWf["input.tap_to_click"] = boolv(wf["input.tap_to_click"], nextWf["input.tap_to_click"]);
                    nextWf["input.tap_and_drag"] = boolv(wf["input.tap_and_drag"], nextWf["input.tap_and_drag"]);
                    nextWf["input.natural_scroll"] = boolv(wf["input.natural_scroll"], nextWf["input.natural_scroll"]);
                    nextWf["input.mouse_natural_scroll"] = boolv(wf["input.mouse_natural_scroll"], nextWf["input.mouse_natural_scroll"]);
                    nextWf["input.disable_touchpad_while_typing"] = boolv(wf["input.disable_touchpad_while_typing"], nextWf["input.disable_touchpad_while_typing"]);
                    nextWf["input.gesture_sensitivity"] = num(wf["input.gesture_sensitivity"], nextWf["input.gesture_sensitivity"]);
                    nextWf["input.touchpad_scroll_speed"] = num(wf["input.touchpad_scroll_speed"], nextWf["input.touchpad_scroll_speed"]);
                    nextWf["input.cursor_size"] = intv(wf["input.cursor_size"], nextWf["input.cursor_size"]);
                    nextWf["input.kb_repeat_delay"] = intv(wf["input.kb_repeat_delay"], nextWf["input.kb_repeat_delay"]);
                    nextWf["input.kb_repeat_rate"] = intv(wf["input.kb_repeat_rate"], nextWf["input.kb_repeat_rate"]);
                    settingsWin.wfConfig = nextWf;

                    const nextHl = Object.assign({}, settingsWin.hlConfig);
                    nextHl["general.grace"] = intv(hl["general.grace"], nextHl["general.grace"]);
                    nextHl["general.hide_cursor"] = boolv(hl["general.hide_cursor"], nextHl["general.hide_cursor"]);
                    nextHl["general.no_fade_in"] = boolv(hl["general.no_fade_in"], nextHl["general.no_fade_in"]);
                    nextHl["background.blur_passes"] = intv(hl["background.blur_passes"], nextHl["background.blur_passes"]);
                    nextHl["background.blur_size"] = intv(hl["background.blur_size"], nextHl["background.blur_size"]);
                    nextHl["background.noise"] = num(hl["background.noise"], nextHl["background.noise"]);
                    nextHl["background.contrast"] = num(hl["background.contrast"], nextHl["background.contrast"]);
                    nextHl["background.brightness"] = num(hl["background.brightness"], nextHl["background.brightness"]);
                    nextHl["background.vibrancy"] = num(hl["background.vibrancy"], nextHl["background.vibrancy"]);
                    nextHl["input-field.rounding"] = intv(hl["input-field.rounding"], nextHl["input-field.rounding"]);
                    nextHl["input-field.outline_thickness"] = intv(hl["input-field.outline_thickness"], nextHl["input-field.outline_thickness"]);
                    nextHl["input-field.dots_size"] = num(hl["input-field.dots_size"], nextHl["input-field.dots_size"]);
                    nextHl["input-field.dots_spacing"] = num(hl["input-field.dots_spacing"], nextHl["input-field.dots_spacing"]);
                    nextHl["input-field.fade_on_empty"] = boolv(hl["input-field.fade_on_empty"], nextHl["input-field.fade_on_empty"]);
                    settingsWin.hlConfig = nextHl;
                    settingsWin.externalRev += 1;
                } catch (e) {}
            }
        }
    }

    // Surgical symlink-safe writer for ~/.config/wayfire.ini
    Timer {
        id: wfSaveTimer
        interval: 240
        onTriggered: {
            const edits = settingsWin._pendingWfEdits;
            if (!edits || Object.keys(edits).length === 0) return;
            settingsWin._pendingWfEdits = ({});
            wfSaver.command = ["python3", "-c",
                "import os, re, sys, json\n" +
                "p = os.path.realpath(os.path.expanduser('~/.config/wayfire.ini'))\n" +
                "edits = json.loads(sys.argv[1])\n" +
                "lines = open(p, encoding='utf-8').readlines()\n" +
                "for sk, val in edits.items():\n" +
                "  sec, key = sk.split('::', 1)\n" +
                "  in_sec = False; replaced = False; sec_end = -1\n" +
                "  for i, line in enumerate(lines):\n" +
                "    m = re.match(r'^\\s*\\[(.+)\\]\\s*$', line)\n" +
                "    if m:\n" +
                "      if in_sec and sec_end < 0: sec_end = i\n" +
                "      sname = m.group(1).strip()\n" +
                "      in_sec = (sname == sec) or (sec == 'output:*' and sname.startswith('output:'))\n" +
                "      continue\n" +
                "    if in_sec and re.match(r'^\\s*' + re.escape(key) + r'\\s*=', line):\n" +
                "      lines[i] = f'{key} = {val}\\n'\n" +
                "      replaced = True; break\n" +
                "  if not replaced and sec_end >= 0:\n" +
                "    lines.insert(sec_end, f'{key} = {val}\\n')\n" +
                "tmp = p + '.tmp'\n" +
                "with open(tmp, 'w', encoding='utf-8') as f: f.writelines(lines)\n" +
                "os.replace(tmp, p)",
                JSON.stringify(edits)
            ];
            wfSaver.running = true;
        }
    }

    Process { id: wfSaver }

    // Surgical symlink-safe writer for ~/.config/hypr/hyprlock.conf
    Timer {
        id: hlSaveTimer
        interval: 240
        onTriggered: {
            const edits = settingsWin._pendingHlEdits;
            if (!edits || Object.keys(edits).length === 0) return;
            settingsWin._pendingHlEdits = ({});
            hlSaver.command = ["python3", "-c",
                "import os, re, sys, json\n" +
                "p = os.path.realpath(os.path.expanduser('~/.config/hypr/hyprlock.conf'))\n" +
                "edits = json.loads(sys.argv[1])\n" +
                "lines = open(p, encoding='utf-8').readlines()\n" +
                "for bk, val in edits.items():\n" +
                "  blk, key = bk.split('::', 1)\n" +
                "  in_blk = False; replaced = False; blk_end = -1\n" +
                "  for i, line in enumerate(lines):\n" +
                "    s = line.strip()\n" +
                "    if s.endswith('{'):\n" +
                "      in_blk = (s[:-1].strip() == blk)\n" +
                "      continue\n" +
                "    if s == '}':\n" +
                "      if in_blk and blk_end < 0: blk_end = i\n" +
                "      in_blk = False; continue\n" +
                "    if in_blk and re.match(r'^\\s*' + re.escape(key) + r'\\s*=', line):\n" +
                "      indent = line[:len(line) - len(line.lstrip())]\n" +
                "      lines[i] = f'{indent}{key} = {val}\\n'\n" +
                "      replaced = True; break\n" +
                "  if not replaced and blk_end >= 0:\n" +
                "    lines.insert(blk_end, f'    {key} = {val}\\n')\n" +
                "tmp = p + '.tmp'\n" +
                "with open(tmp, 'w', encoding='utf-8') as f: f.writelines(lines)\n" +
                "os.replace(tmp, p)",
                JSON.stringify(edits)
            ];
            hlSaver.running = true;
        }
    }

    Process { id: hlSaver }

    // =========================================================================
    // REUSABLE SETTINGS UI PRIMITIVES
    // =========================================================================

    component SectionCard: Rectangle {
        id: secCard
        property string title: ""
        property string icon: ""
        default property alias body: secBody.data

        Layout.fillWidth: true
        implicitHeight: secOuter.implicitHeight + 24
        radius: Theme.radiusMd
        color: Theme.glassTile
        border.width: 1
        border.color: Theme.glassBorder

        ColumnLayout {
            id: secOuter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 10

            RowLayout {
                visible: secCard.title !== ""
                Layout.fillWidth: true
                spacing: 6

                MaterialIcon {
                    visible: secCard.icon !== ""
                    icon: secCard.icon
                    size: 15
                    color: Theme.accent
                }

                Text {
                    text: secCard.title
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: Theme.textPrimary
                    Layout.fillWidth: true
                }
            }

            ColumnLayout {
                id: secBody
                Layout.fillWidth: true
                spacing: 10
            }
        }
    }

    component ToggleRow: RowLayout {
        id: togRow
        property string label: ""
        property string desc: ""
        property bool checked: false
        property bool overridden: false
        signal toggled(bool nextValue)
        signal resetOverride()

        Layout.fillWidth: true
        spacing: 10

        Column {
            Layout.fillWidth: true
            spacing: 1

            Row {
                spacing: 6
                Text {
                    text: togRow.label
                    font.family: Theme.fontSans
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.textPrimary
                }
                Rectangle {
                    visible: togRow.overridden
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.accent
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Text {
                visible: togRow.desc !== ""
                text: togRow.desc
                font.family: Theme.fontSans
                font.pixelSize: 10
                color: Theme.textMuted
                elide: Text.ElideRight
                width: parent.width
            }
        }

        Rectangle {
            visible: togRow.overridden
            implicitWidth: 20
            implicitHeight: 20
            radius: 10
            color: togResetM.containsMouse ? Theme.glassTileHover : "transparent"
            MaterialIcon {
                anchors.centerIn: parent
                icon: "undo"
                size: 13
                color: Theme.textSecondary
            }
            MouseArea {
                id: togResetM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: togRow.resetOverride()
            }
        }

        Rectangle {
            implicitWidth: 38
            implicitHeight: 22
            radius: 11
            color: togRow.checked ? Theme.accent : Theme.switchTrackOff
            border.width: 1
            border.color: togRow.checked ? Theme.accentBorder : Theme.glassBorder

            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            Rectangle {
                width: 16
                height: 16
                radius: 8
                y: 3
                x: togRow.checked ? 19 : 3
                color: togRow.checked ? Theme.accentFg : Theme.switchKnobOff
                Behavior on x { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: togRow.toggled(!togRow.checked)
            }
        }
    }

    component SliderRow: ColumnLayout {
        id: sldRow
        property string label: ""
        property real value: 0
        property real minValue: 0
        property real maxValue: 100
        property real stepSize: 1
        property int decimals: 0
        property string suffix: ""
        property bool overridden: false
        signal valueEdited(real nextValue)
        signal resetOverride()

        readonly property real norm: Math.max(0, Math.min(1, (value - minValue) / Math.max(0.00001, maxValue - minValue)))

        function _snap(raw) {
            let v = Math.max(minValue, Math.min(maxValue, raw));
            if (stepSize > 0) {
                v = Math.round((v - minValue) / stepSize) * stepSize + minValue;
                v = Math.max(minValue, Math.min(maxValue, v));
            }
            const f = Math.pow(10, Math.max(0, decimals));
            return Math.round(v * f) / f;
        }

        Layout.fillWidth: true
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: sldRow.label
                font.family: Theme.fontSans
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textPrimary
            }

            Rectangle {
                visible: sldRow.overridden
                Layout.preferredWidth: 6
                Layout.preferredHeight: 6
                radius: 3
                color: Theme.accent
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                visible: sldRow.overridden
                implicitWidth: 18
                implicitHeight: 18
                radius: 9
                color: sldResetM.containsMouse ? Theme.glassTileHover : "transparent"
                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "undo"
                    size: 12
                    color: Theme.textSecondary
                }
                MouseArea {
                    id: sldResetM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sldRow.resetOverride()
                }
            }

            Text {
                text: sldRow.value.toFixed(sldRow.decimals) + sldRow.suffix
                font.family: Theme.fontMono
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Theme.accent
            }
        }

        Item {
            id: trackHit
            Layout.fillWidth: true
            Layout.preferredHeight: 20

            Rectangle {
                id: trackBg
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 6
                radius: 3
                color: Theme.trackBg
                border.width: 1
                border.color: Theme.glassBorder

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.max(6, parent.width * sldRow.norm)
                    radius: 3
                    color: Theme.accent
                }
            }

            Rectangle {
                width: 14
                height: 14
                radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, sldRow.norm * (parent.width - width)))
                color: "#ffffff"
                border.width: 1.5
                border.color: Theme.accent
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                function updateFromX(mx) {
                    const ratio = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                    const v = sldRow._snap(sldRow.minValue + ratio * (sldRow.maxValue - sldRow.minValue));
                    sldRow.valueEdited(v);
                }

                onPressed: mouse => updateFromX(mouse.x)
                onPositionChanged: mouse => { if (pressed) updateFromX(mouse.x); }
            }
        }
    }

    component TextFieldRow: RowLayout {
        id: tfRow
        property string label: ""
        property string value: ""
        property string placeholder: ""
        signal textCommitted(string nextText)

        Layout.fillWidth: true
        spacing: 10

        Text {
            text: tfRow.label
            font.family: Theme.fontSans
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.textPrimary
            Layout.preferredWidth: 165
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: Theme.radiusXs
            color: Theme.inputBg
            border.width: 1
            border.color: tfInput.activeFocus ? Theme.accentBorder : Theme.glassBorder

            TextInput {
                id: tfInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.fontMono
                font.pixelSize: 11
                color: Theme.textPrimary
                selectionColor: Theme.accentSoft
                selectedTextColor: Theme.textPrimary
                clip: true

                onEditingFinished: tfRow.textCommitted(text)
                Keys.onReturnPressed: {
                    tfRow.textCommitted(text);
                    focus = false;
                }
                Keys.onEscapePressed: focus = false
            }

            Binding {
                target: tfInput
                property: "text"
                value: tfRow.value
                when: !tfInput.activeFocus
            }

            Text {
                visible: tfInput.text === "" && tfRow.placeholder !== ""
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: tfRow.placeholder
                font.family: Theme.fontMono
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }
    }

    component ChoiceRow: ColumnLayout {
        id: chRow
        property string label: ""
        property string currentValue: ""
        property var choices: [] // [{ label, value }]
        signal selected(string val)

        Layout.fillWidth: true
        spacing: 6

        Text {
            visible: chRow.label !== ""
            text: chRow.label
            font.family: Theme.fontSans
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.textPrimary
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: chRow.choices

                Rectangle {
                    required property var modelData
                    readonly property bool isSelected: String(modelData.value) === String(chRow.currentValue)

                    implicitWidth: chLbl.implicitWidth + 16
                    implicitHeight: 26
                    radius: Theme.radiusPill
                    color: isSelected
                        ? Theme.accentSoft
                        : (chM.containsMouse ? Theme.glassTileHover : Theme.trackBg)
                    border.width: 1
                    border.color: isSelected ? Theme.accentBorder : Theme.glassBorder

                    Text {
                        id: chLbl
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.fontSans
                        font.pixelSize: 11
                        font.weight: isSelected ? Font.DemiBold : Font.Medium
                        color: isSelected ? Theme.accent : Theme.textSecondary
                    }

                    MouseArea {
                        id: chM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: chRow.selected(String(modelData.value))
                    }
                }
            }
        }
    }

    // =========================================================================
    // MAIN SETTINGS MODAL CARD
    // =========================================================================

    GlassCard {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Theme.barHeight + 14
        width: Math.min(720, parent.width - 40)
        height: Math.min(640, parent.height - Theme.barHeight - 54)
        radius: Theme.radiusLg
        elevated: true
        borderAlpha: 0.24
        backdrop: settingsWin.backdrop
        bouncyReveal: true
        revealed: settingsWin.revealed
        revealEdge: Item.Top

        // Absorb clicks inside popover
        MouseArea { anchors.fill: parent }
        Keys.onEscapePressed: ShellState.closePopovers()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // TOP HEADER BAR
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 10
                    color: Theme.accentSoft
                    border.width: 1
                    border.color: Theme.accentBorder

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "tune"
                        size: 18
                        color: Theme.accent
                    }
                }

                Column {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Material Glass Settings"
                        font.family: Theme.fontSans
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }

                    Text {
                        text: {
                            if (settingsWin.activeTab === "general") return "~/.config/material-glass/shell.json · state";
                            if (settingsWin.activeTab === "glass") return "~/.config/material-glass/liquid-glass.json · live shader";
                            if (settingsWin.activeTab === "wayfire") return "~/.config/wayfire.ini · live reload";
                            return "~/.config/hypr/hyprlock.conf";
                        }
                        font.family: Theme.fontMono
                        font.pixelSize: 10
                        color: Theme.textMuted
                    }
                }

                // Reload Shell quick button
                Rectangle {
                    implicitWidth: reloadRow.implicitWidth + 16
                    implicitHeight: 28
                    radius: Theme.radiusPill
                    color: reloadBtnM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder

                    Row {
                        id: reloadRow
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialIcon {
                            icon: "refresh"
                            size: 14
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: "Reload"
                            font.family: Theme.fontSans
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Theme.textSecondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: reloadBtnM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.reload(false)
                    }
                }

                // Close button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: closeM.containsMouse ? Theme.glassTileHover : Theme.glassTile
                    border.width: 1
                    border.color: Theme.glassBorder

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "close"
                        size: 16
                        color: Theme.textPrimary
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

            // CATEGORY TAB BAR
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { id: "general", label: "Shell & Theme", ic: "palette" },
                        { id: "glass", label: "Liquid Glass", ic: "lens_blur" },
                        { id: "wayfire", label: "Wayfire", ic: "web_asset" },
                        { id: "lock", label: "Lock Screen", ic: "lock" }
                    ]

                    Rectangle {
                        required property var modelData
                        readonly property bool active: settingsWin.activeTab === modelData.id

                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: Theme.radiusPill
                        color: active
                            ? Theme.accentSoft
                            : (tabM.containsMouse ? Theme.glassTileHover : Theme.glassTile)
                        border.width: 1
                        border.color: active ? Theme.accentBorder : Theme.glassBorder

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialIcon {
                                icon: modelData.ic
                                size: 15
                                color: active ? Theme.accent : Theme.textSecondary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: modelData.label
                                font.family: Theme.fontSans
                                font.pixelSize: 12
                                font.weight: active ? Font.DemiBold : Font.Medium
                                color: active ? Theme.accent : Theme.textPrimary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: tabM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                settingsWin.activeTab = modelData.id;
                                scrollView.contentY = 0;
                            }
                        }
                    }
                }
            }

            // SCROLLABLE SETTINGS BODY
            Flickable {
                id: scrollView
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: bodyColumn.implicitHeight + 8
                flickableDirection: Flickable.VerticalFlick
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: bodyColumn
                    width: scrollView.width
                    spacing: 12

                    // =========================================================
                    // TAB 1: SHELL, THEME, CLOCK, WORKSPACES & WALLPAPER
                    // =========================================================
                    ColumnLayout {
                        visible: settingsWin.activeTab === "general"
                        Layout.fillWidth: true
                        spacing: 12

                        SectionCard {
                            title: "Shell & Desktop"
                            icon: "desktop_windows"

                            ToggleRow {
                                label: "Liquid Glass Shader"
                                desc: "Hardware-accelerated Snell refraction & specular bevel lighting"
                                checked: ShellState.liquidGlassEnabled
                                onToggled: ShellState.toggleLiquidGlass()
                            }

                            ToggleRow {
                                label: "Auto-Hide Dock"
                                desc: "Reveal floating dock when pointer touches the bottom edge"
                                checked: ShellState.dockAutoHide
                                onToggled: ShellState.toggleDockAutoHide()
                            }

                            ToggleRow {
                                label: "Desktop Widgets"
                                desc: "Show clock, telemetry rings, and media visualizer on desktop"
                                checked: ShellState.widgetsVisible
                                onToggled: v => ShellState.widgetsVisible = v
                            }

                            ToggleRow {
                                label: "Wobbly Windows"
                                desc: "Toggle Wayfire wobbly physics plugin in wayfire.ini"
                                checked: ShellState.wobblyEnabled
                                onToggled: ShellState.toggleWobbly()
                            }
                        }

                        SectionCard {
                            title: "Wallpaper"
                            icon: "wallpaper"

                            ChoiceRow {
                                label: "Target Mode (" + (settingsWin.wpEditMode === "light" ? _basename(ShellState.lightWallpaper) : _basename(ShellState.darkWallpaper)) + ")"
                                currentValue: settingsWin.wpEditMode
                                choices: [
                                    { label: "Dark Mode", value: "dark" },
                                    { label: "Light Mode", value: "light" }
                                ]
                                onSelected: val => settingsWin.wpEditMode = val
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Flickable {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 62
                                    contentWidth: wpRow.implicitWidth
                                    flickableDirection: Flickable.HorizontalFlick
                                    clip: true

                                    Row {
                                        id: wpRow
                                        spacing: 8

                                        Repeater {
                                            model: ShellState.wallpapers

                                            ClippingRectangle {
                                                id: wpItem
                                                required property string modelData
                                                readonly property string targetWp: settingsWin.wpEditMode === "light" ? ShellState.lightWallpaper : ShellState.darkWallpaper
                                                readonly property bool isCur: modelData === targetWp

                                                width: 84
                                                height: 56
                                                radius: 10
                                                color: Theme.glassTile
                                                border.width: isCur ? 2 : 1
                                                border.color: isCur ? Theme.accent : Theme.glassBorder

                                                Image {
                                                    anchors.fill: parent
                                                    source: "file://" + wpItem.modelData
                                                    fillMode: Image.PreserveAspectCrop
                                                    sourceSize.width: 168
                                                    sourceSize.height: 112
                                                    asynchronous: true
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: ShellState.setWallpaper(wpItem.modelData, settingsWin.wpEditMode)
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 16
                                    color: wpRefM.containsMouse ? Theme.glassTileHover : Theme.trackBg
                                    border.width: 1
                                    border.color: Theme.glassBorder

                                    MaterialIcon {
                                        anchors.centerIn: parent
                                        icon: "refresh"
                                        size: 16
                                        color: Theme.textPrimary
                                    }

                                    MouseArea {
                                        id: wpRefM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ShellState.refreshWallpapers()
                                    }
                                }
                            }
                        }

                        SectionCard {
                            title: "Material 3 Dynamic Theme"
                            icon: "palette"

                            ChoiceRow {
                                label: "Appearance Mode"
                                currentValue: Theme.effectiveMode
                                choices: [
                                    { label: "Dark", value: "dark" },
                                    { label: "Light", value: "light" }
                                ]
                                onSelected: val => {
                                    ShellConfig.setSetting("themeAutoSchedule", false);
                                    ShellConfig.setSetting("themeMode", val);
                                }
                            }

                            ToggleRow {
                                label: "Auto-Switch by Time of Day"
                                desc: "Transitions theme & wallpaper on schedule (Active: " + (Theme.isLight ? "Light" : "Dark") + ")"
                                checked: ShellConfig.themeAutoSchedule
                                onToggled: v => ShellConfig.setSetting("themeAutoSchedule", v)
                            }

                            TextFieldRow {
                                label: "Light Mode Starts (HH:MM)"
                                value: ShellConfig.themeLightStart
                                placeholder: "07:00"
                                onTextCommitted: t => ShellConfig.setSetting("themeLightStart", t)
                            }

                            TextFieldRow {
                                label: "Dark Mode Starts (HH:MM)"
                                value: ShellConfig.themeDarkStart
                                placeholder: "19:00"
                                onTextCommitted: t => ShellConfig.setSetting("themeDarkStart", t)
                            }

                            ToggleRow {
                                label: "Dynamic Theme from Playing Audio"
                                desc: "Adapt Material 3 palette from active track album art when playing"
                                checked: ShellConfig.themeDynamicFromAudio
                                onToggled: v => ShellConfig.setSetting("themeDynamicFromAudio", v)
                            }

                            ToggleRow {
                                label: "Apply System-Wide"
                                desc: "Sync palette to GTK 3/4, GNOME accent-color, and Wayfire colors"
                                checked: ShellConfig.themeApplySystem
                                onToggled: v => ShellConfig.setSetting("themeApplySystem", v)
                            }

                            ChoiceRow {
                                label: "Scheme Variant"
                                currentValue: ShellConfig.themeSchemeType
                                choices: [
                                    { label: "Tonal Spot", value: "scheme-tonal-spot" },
                                    { label: "Vibrant", value: "scheme-vibrant" },
                                    { label: "Expressive", value: "scheme-expressive" },
                                    { label: "Fidelity", value: "scheme-fidelity" },
                                    { label: "Content", value: "scheme-content" },
                                    { label: "Fruit Salad", value: "scheme-fruit-salad" },
                                    { label: "Monochrome", value: "scheme-monochrome" },
                                    { label: "Neutral", value: "scheme-neutral" },
                                    { label: "Rainbow", value: "scheme-rainbow" },
                                    { label: "Smart", value: "scheme-smart" }
                                ]
                                onSelected: val => ShellConfig.setSetting("themeSchemeType", val)
                            }
                        }

                        SectionCard {
                            title: "Top Bar Clock"
                            icon: "schedule"

                            ToggleRow {
                                label: "Show Date"
                                checked: ShellConfig.clockShowDate
                                onToggled: v => ShellConfig.setSetting("clockShowDate", v)
                            }

                            TextFieldRow {
                                label: "Date Format (Qt)"
                                value: ShellConfig.clockDateFormat
                                placeholder: "ddd MMM d"
                                onTextCommitted: t => ShellConfig.setSetting("clockDateFormat", t)
                            }

                            ToggleRow {
                                label: "Show Seconds"
                                checked: ShellConfig.clockShowSeconds
                                onToggled: v => ShellConfig.setSetting("clockShowSeconds", v)
                            }

                            ToggleRow {
                                label: "12-Hour Clock"
                                checked: ShellConfig.clockUse12Hour
                                onToggled: v => ShellConfig.setSetting("clockUse12Hour", v)
                            }

                            TextFieldRow {
                                label: "Custom Time Format"
                                value: ShellConfig.clockTimeFormat
                                placeholder: "Leave empty for automatic"
                                onTextCommitted: t => ShellConfig.setSetting("clockTimeFormat", t)
                            }

                            SliderRow {
                                label: "Font Size"
                                value: ShellConfig.clockFontSize
                                minValue: 8
                                maxValue: 22
                                stepSize: 1
                                decimals: 0
                                suffix: " px"
                                onValueEdited: v => ShellConfig.setSetting("clockFontSize", v)
                            }

                            SliderRow {
                                label: "Letter Spacing"
                                value: ShellConfig.clockLetterSpacing
                                minValue: -1.0
                                maxValue: 6.0
                                stepSize: 0.1
                                decimals: 1
                                suffix: " px"
                                onValueEdited: v => ShellConfig.setSetting("clockLetterSpacing", v)
                            }

                            TextFieldRow {
                                label: "Font Family"
                                value: ShellConfig.clockFontFamily
                                placeholder: "Adwaita Sans (default)"
                                onTextCommitted: t => ShellConfig.setSetting("clockFontFamily", t)
                            }
                        }

                        SectionCard {
                            title: "Dynamic Island"
                            icon: "pill"

                            ChoiceRow {
                                label: "Compact Bar Activity"
                                currentValue: ShellConfig.islandCompactActivity
                                choices: [
                                    { label: "Antigravity Agents", value: "antigravity" },
                                    { label: "Media", value: "media" }
                                ]
                                onSelected: v => ShellConfig.setSetting("islandCompactActivity", v)
                            }

                            ToggleRow {
                                label: "Peek on Media Changes"
                                desc: "Briefly scroll track title & artist when playback starts or changes"
                                checked: ShellConfig.islandPeekMedia
                                onToggled: v => ShellConfig.setSetting("islandPeekMedia", v)
                            }

                            ToggleRow {
                                label: "Peek on Agent Checklist Steps"
                                desc: "Briefly announce each completed Antigravity checklist step"
                                checked: ShellConfig.islandPeekAgentSteps
                                onToggled: v => ShellConfig.setSetting("islandPeekAgentSteps", v)
                            }

                            ToggleRow {
                                label: "Peek on Agent Completion"
                                desc: "Celebrate when an Antigravity checklist or turn finishes"
                                checked: ShellConfig.islandPeekAgentDone
                                onToggled: v => ShellConfig.setSetting("islandPeekAgentDone", v)
                            }

                            ToggleRow {
                                label: "Peek on Agent Questions"
                                desc: "Alert immediately when Antigravity calls ask_question"
                                checked: ShellConfig.islandPeekAgentQuestion
                                onToggled: v => ShellConfig.setSetting("islandPeekAgentQuestion", v)
                            }

                            SliderRow {
                                label: "Peek Hold Duration"
                                value: ShellConfig.islandPeekHoldMs / 1000.0
                                minValue: 1.5
                                maxValue: 8.0
                                stepSize: 0.5
                                decimals: 1
                                suffix: " s"
                                onValueEdited: v => ShellConfig.setSetting("islandPeekHoldMs", Math.round(v * 1000))
                            }

                            SliderRow {
                                label: "Expanded Width"
                                value: ShellConfig.islandExpandedWidth
                                minValue: 340
                                maxValue: 540
                                stepSize: 10
                                decimals: 0
                                suffix: " px"
                                onValueEdited: v => ShellConfig.setSetting("islandExpandedWidth", v)
                            }
                        }

                        SectionCard {
                            title: "Music & Media"
                            icon: "music_note"

                            ChoiceRow {
                                label: "Music Source"
                                currentValue: ShellConfig.mediaAllowedPlayers.length === 0 ? "all" : "specific"
                                choices: [
                                    { label: "Specific Apps", value: "specific" },
                                    { label: "All Apps", value: "all" }
                                ]
                                onSelected: val => {
                                    if (val === "all") {
                                        if (ShellConfig.mediaAllowedPlayers.length > 0) {
                                            settingsWin._lastAllowedPlayers = ShellConfig.mediaAllowedPlayers.slice();
                                        }
                                        ShellConfig.setSetting("mediaAllowedPlayers", []);
                                    } else if (ShellConfig.mediaAllowedPlayers.length === 0) {
                                        const restore = (settingsWin._lastAllowedPlayers && settingsWin._lastAllowedPlayers.length > 0)
                                            ? settingsWin._lastAllowedPlayers
                                            : ["Aeri"];
                                        ShellConfig.setSetting("mediaAllowedPlayers", restore);
                                    }
                                }
                            }

                            TextFieldRow {
                                visible: ShellConfig.mediaAllowedPlayers.length > 0
                                label: "Allowed Apps"
                                value: ShellConfig.mediaAllowedPlayers.join(", ")
                                placeholder: "Aeri, Spotify, ..."
                                onTextCommitted: t => {
                                    const parsed = ShellConfig._playerList(t, []);
                                    if (parsed.length > 0) settingsWin._lastAllowedPlayers = parsed.slice();
                                    ShellConfig.setSetting("mediaAllowedPlayers", parsed);
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: ShellConfig.mediaAllowedPlayers.length === 0
                                            ? "Detected Players (click to filter)"
                                            : "Active & Configured Players"
                                        font.family: Theme.fontSans
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: Theme.textSecondary
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        text: SystemService.hasActiveMedia
                                            ? ("Using: " + (SystemService.mediaIdentity || "Player"))
                                            : "No matching player"
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        color: SystemService.hasActiveMedia ? Theme.accent : Theme.textMuted
                                    }
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: settingsWin._mediaPlayerChips.length > 0

                                    Repeater {
                                        model: settingsWin._mediaPlayerChips

                                        Rectangle {
                                            required property var modelData
                                            readonly property bool isSel: !!modelData.selected

                                            implicitWidth: chipRow.implicitWidth + 16
                                            implicitHeight: 26
                                            radius: Theme.radiusPill
                                            color: isSel
                                                ? Theme.accentSoft
                                                : (chipM.containsMouse ? Theme.glassTileHover : Theme.trackBg)
                                            border.width: 1
                                            border.color: isSel ? Theme.accentBorder : Theme.glassBorder

                                            Row {
                                                id: chipRow
                                                anchors.centerIn: parent
                                                spacing: 5

                                                Rectangle {
                                                    visible: !!modelData.running
                                                    width: 6
                                                    height: 6
                                                    radius: 3
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: modelData.isPlaying
                                                        ? Theme.accent
                                                        : Theme.textMuted
                                                }

                                                Text {
                                                    text: modelData.label
                                                    font.family: Theme.fontSans
                                                    font.pixelSize: 11
                                                    font.weight: isSel ? Font.DemiBold : Font.Medium
                                                    color: isSel ? Theme.accent : Theme.textSecondary
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                            }

                                            MouseArea {
                                                id: chipM
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: settingsWin._toggleAllowedPlayerChip(modelData)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: "Applies to all music widgets & album-art theming. Matches MPRIS app name, desktop entry, or bus name; order sets priority."
                                    font.family: Theme.fontSans
                                    font.pixelSize: 10
                                    color: Theme.textMuted
                                }
                            }
                        }

                        SectionCard {
                            title: "Dynamic Workspaces"
                            icon: "view_carousel"

                            ToggleRow {
                                label: "GNOME-Style Dynamic Spaces"
                                desc: "Automatically grow/shrink horizontal spaces based on open windows"
                                checked: ShellConfig.workspacesDynamic
                                onToggled: v => ShellConfig.setSetting("workspacesDynamic", v)
                            }

                            SliderRow {
                                label: "Minimum Spaces"
                                value: ShellConfig.workspacesMinCount
                                minValue: 1
                                maxValue: 12
                                stepSize: 1
                                decimals: 0
                                onValueEdited: v => ShellConfig.setSetting("workspacesMinCount", v)
                            }

                            SliderRow {
                                label: "Maximum Spaces"
                                value: ShellConfig.workspacesMaxCount
                                minValue: ShellConfig.workspacesMinCount
                                maxValue: 12
                                stepSize: 1
                                decimals: 0
                                onValueEdited: v => ShellConfig.setSetting("workspacesMaxCount", v)
                            }
                        }
                    }

                    // =========================================================
                    // TAB 2: LIQUID GLASS SHADER (GLOBAL DARK & LIGHT PROFILES)
                    // =========================================================
                    ColumnLayout {
                        visible: settingsWin.activeTab === "glass"
                        Layout.fillWidth: true
                        spacing: 12

                        // Global theme mode profile selector (every glass surface adheres to these profiles)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: [
                                    { id: "dark", label: "Dark Glass", icon: "dark_mode" },
                                    { id: "light", label: "Light Glass", icon: "light_mode" }
                                ]

                                Rectangle {
                                    required property var modelData
                                    readonly property bool isCur: settingsWin.glassMode === modelData.id

                                    implicitWidth: modeRow.implicitWidth + 20
                                    Layout.preferredHeight: 28
                                    radius: Theme.radiusPill
                                    color: isCur ? Theme.accentSoft : (modeM.containsMouse ? Theme.glassTileHover : Theme.glassTile)
                                    border.width: 1
                                    border.color: isCur ? Theme.accentBorder : Theme.glassBorder

                                    Row {
                                        id: modeRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        MaterialIcon {
                                            icon: modelData.icon
                                            size: 14
                                            color: isCur ? Theme.accent : Theme.textSecondary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: modelData.label
                                            font.family: Theme.fontSans
                                            font.pixelSize: 11
                                            font.weight: isCur ? Font.DemiBold : Font.Medium
                                            color: isCur ? Theme.accent : Theme.textSecondary
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    MouseArea {
                                        id: modeM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: settingsWin.glassMode = modelData.id
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                visible: settingsWin.glassMode === "light" && settingsWin._glassOverrideCount() > 0
                                implicitWidth: clrLbl.implicitWidth + 16
                                Layout.preferredHeight: 26
                                radius: Theme.radiusPill
                                color: clrM.containsMouse ? Theme.dangerSoft : Theme.glassTile
                                border.width: 1
                                border.color: clrM.containsMouse ? Theme.red : Theme.glassBorder

                                Text {
                                    id: clrLbl
                                    anchors.centerIn: parent
                                    text: "Reset light defaults (" + settingsWin._glassOverrideCount() + ")"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    color: Theme.textSecondary
                                }

                                MouseArea {
                                    id: clrM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: settingsWin._clearAllGlassOverrides()
                                }
                            }

                            Rectangle {
                                visible: settingsWin.glassMode !== Theme.effectiveMode
                                implicitWidth: prevLbl.implicitWidth + 16
                                Layout.preferredHeight: 26
                                radius: Theme.radiusPill
                                color: prevM.containsMouse ? Theme.accentSoft : Theme.glassTile
                                border.width: 1
                                border.color: prevM.containsMouse ? Theme.accentBorder : Theme.glassBorder

                                Text {
                                    id: prevLbl
                                    anchors.centerIn: parent
                                    text: "Preview " + (settingsWin.glassMode === "light" ? "Light" : "Dark") + " Mode"
                                    font.family: Theme.fontSans
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    color: prevM.containsMouse ? Theme.accent : Theme.textSecondary
                                }

                                MouseArea {
                                    id: prevM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Theme.setMode(settingsWin.glassMode)
                                }
                            }
                        }

                        SectionCard {
                            title: "Glass Surface & Material"
                            icon: "blur_on"

                            ChoiceRow {
                                label: "Surface Style"
                                currentValue: settingsWin._glassVal("surfaceStyle", "hybrid")
                                choices: [
                                    { label: "Hybrid", value: "hybrid" },
                                    { label: "Frosted", value: "frosted" },
                                    { label: "Clear", value: "clear" },
                                    { label: "Liquid", value: "liquid" }
                                ]
                                onSelected: val => GlassConfig.setParam("surfaceStyle", val, settingsWin.glassMode)
                            }
                            SliderRow {
                                label: "Squircle Smoothing"
                                value: settingsWin._glassVal("squircleSmoothing", 100)
                                minValue: 0; maxValue: 100; stepSize: 1; decimals: 0; suffix: "%"
                                overridden: settingsWin._glassHasOverride("squircleSmoothing")
                                onValueEdited: v => GlassConfig.setParam("squircleSmoothing", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "squircleSmoothing")
                            }
                            SliderRow {
                                label: "Frost Material Amount"
                                value: settingsWin._glassVal("tintAmount", 0.5)
                                minValue: 0; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("tintAmount")
                                onValueEdited: v => GlassConfig.setParam("tintAmount", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "tintAmount")
                            }
                            SliderRow {
                                label: "Bezel Width"
                                value: settingsWin._glassVal("bezelWidth", 20)
                                minValue: 4; maxValue: 48; stepSize: 1; decimals: 0; suffix: " px"
                                overridden: settingsWin._glassHasOverride("bezelWidth")
                                onValueEdited: v => GlassConfig.setParam("bezelWidth", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "bezelWidth")
                            }
                            SliderRow {
                                label: "Refraction Pull"
                                value: settingsWin._glassVal("refraction", 1.0)
                                minValue: 0; maxValue: 2.0; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("refraction")
                                onValueEdited: v => GlassConfig.setParam("refraction", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "refraction")
                            }
                            SliderRow {
                                label: "Spectral Dispersion"
                                value: settingsWin._glassVal("dispersion", 0.16)
                                minValue: 0; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("dispersion")
                                onValueEdited: v => GlassConfig.setParam("dispersion", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "dispersion")
                            }
                            SliderRow {
                                label: "Blur Radius"
                                value: settingsWin._glassVal("blurRadius", 10)
                                minValue: 0; maxValue: 32; stepSize: 1; decimals: 0; suffix: " px"
                                overridden: settingsWin._glassHasOverride("blurRadius")
                                onValueEdited: v => GlassConfig.setParam("blurRadius", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "blurRadius")
                            }
                            SliderRow {
                                label: "Frost Gamma"
                                value: settingsWin._glassVal("frostGamma", 0.8)
                                minValue: 0.4; maxValue: 2.2; stepSize: 0.05; decimals: 2
                                overridden: settingsWin._glassHasOverride("frostGamma")
                                onValueEdited: v => GlassConfig.setParam("frostGamma", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "frostGamma")
                            }
                            SliderRow {
                                label: "Color Saturation"
                                value: settingsWin._glassVal("saturation", 1.3)
                                minValue: 0.5; maxValue: 2.2; stepSize: 0.05; decimals: 2
                                overridden: settingsWin._glassHasOverride("saturation")
                                onValueEdited: v => GlassConfig.setParam("saturation", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "saturation")
                            }
                            SliderRow {
                                label: "Adaptive Scrim"
                                value: settingsWin._glassVal("adaptiveScrim", 0.12)
                                minValue: 0; maxValue: 0.8; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("adaptiveScrim")
                                onValueEdited: v => GlassConfig.setParam("adaptiveScrim", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "adaptiveScrim")
                            }
                        }

                        SectionCard {
                            title: "Tone Curve & Tint (RGBA)"
                            icon: "colorize"

                            SliderRow {
                                label: "Tone Lift"
                                value: settingsWin._glassVal("toneLift", 0.118)
                                minValue: 0; maxValue: 0.85; stepSize: 0.01; decimals: 3
                                overridden: settingsWin._glassHasOverride("toneLift")
                                onValueEdited: v => GlassConfig.setParam("toneLift", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "toneLift")
                            }
                            SliderRow {
                                label: "Tone Gain"
                                value: settingsWin._glassVal("toneGain", 0.62)
                                minValue: 0.1; maxValue: 1.4; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("toneGain")
                                onValueEdited: v => GlassConfig.setParam("toneGain", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "toneGain")
                            }
                            SliderRow {
                                label: "Tone Curve"
                                value: settingsWin._glassVal("toneCurve", 0.34)
                                minValue: 0; maxValue: 0.8; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("toneCurve")
                                onValueEdited: v => GlassConfig.setParam("toneCurve", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "toneCurve")
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    readonly property var t: settingsWin._glassTint()
                                    Layout.preferredWidth: 34; Layout.preferredHeight: 22; radius: 6
                                    color: Qt.rgba((t.r || 0) / 255, (t.g || 0) / 255, (t.b || 0) / 255, Math.max(0.25, t.a || 0))
                                    border.width: 1; border.color: Theme.glassBorderStrong
                                }
                                Text {
                                    readonly property var t: settingsWin._glassTint()
                                    text: "rgba(" + Math.round(t.r || 0) + ", " + Math.round(t.g || 0) + ", " + Math.round(t.b || 0) + ", " + Number(t.a || 0).toFixed(2) + ")"
                                    font.family: Theme.fontMono; font.pixelSize: 11; color: Theme.textSecondary
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    visible: settingsWin._glassHasOverride("tint")
                                    Layout.preferredWidth: 52; Layout.preferredHeight: 20; radius: 10
                                    color: tintResM.containsMouse ? Theme.glassTileHover : "transparent"
                                    border.width: 1; border.color: Theme.glassBorder
                                    Text { anchors.centerIn: parent; text: "Reset"; font.family: Theme.fontSans; font.pixelSize: 10; color: Theme.textSecondary }
                                    MouseArea {
                                        id: tintResM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: GlassConfig.clearOverride(settingsWin.glassMode, "tint")
                                    }
                                }
                            }

                            SliderRow {
                                label: "Red"
                                value: settingsWin._glassTint().r
                                minValue: 0; maxValue: 255; stepSize: 1; decimals: 0
                                onValueEdited: v => GlassConfig.setTintParam("r", v, settingsWin.glassMode)
                            }
                            SliderRow {
                                label: "Green"
                                value: settingsWin._glassTint().g
                                minValue: 0; maxValue: 255; stepSize: 1; decimals: 0
                                onValueEdited: v => GlassConfig.setTintParam("g", v, settingsWin.glassMode)
                            }
                            SliderRow {
                                label: "Blue"
                                value: settingsWin._glassTint().b
                                minValue: 0; maxValue: 255; stepSize: 1; decimals: 0
                                onValueEdited: v => GlassConfig.setTintParam("b", v, settingsWin.glassMode)
                            }
                            SliderRow {
                                label: "Alpha"
                                value: settingsWin._glassTint().a
                                minValue: 0; maxValue: 1; stepSize: 0.01; decimals: 2
                                onValueEdited: v => GlassConfig.setTintParam("a", v, settingsWin.glassMode)
                            }
                        }

                        SectionCard {
                            title: "Rim Lighting, Reflections & Mirror"
                            icon: "flare"

                            SliderRow {
                                label: "Rim Shine"
                                value: settingsWin._glassVal("shine", 0.41)
                                minValue: 0; maxValue: 1.0; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("shine")
                                onValueEdited: v => GlassConfig.setParam("shine", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "shine")
                            }
                            SliderRow {
                                label: "Inner Rim Sheen"
                                value: settingsWin._glassVal("sheen", 0.085)
                                minValue: 0; maxValue: 0.5; stepSize: 0.005; decimals: 3
                                overridden: settingsWin._glassHasOverride("sheen")
                                onValueEdited: v => GlassConfig.setParam("sheen", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "sheen")
                            }
                            SliderRow {
                                label: "Exterior Hairline"
                                value: settingsWin._glassVal("hairline", 0.44)
                                minValue: 0; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("hairline")
                                onValueEdited: v => GlassConfig.setParam("hairline", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "hairline")
                            }
                            SliderRow {
                                label: "Hairline Top/Bottom Cap"
                                value: settingsWin._glassVal("hairlineCap", 0.0)
                                minValue: 0; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("hairlineCap")
                                onValueEdited: v => GlassConfig.setParam("hairlineCap", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "hairlineCap")
                            }
                            SliderRow {
                                label: "Pointer Light Follow"
                                value: settingsWin._glassVal("pointerFollow", 1.0)
                                minValue: 0; maxValue: 1.0; stepSize: 0.05; decimals: 2
                                overridden: settingsWin._glassHasOverride("pointerFollow")
                                onValueEdited: v => GlassConfig.setParam("pointerFollow", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "pointerFollow")
                            }
                            SliderRow {
                                label: "Liquid Rim Intensity"
                                value: settingsWin._glassVal("rimIntensity", 0.55)
                                minValue: 0; maxValue: 1.5; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("rimIntensity")
                                onValueEdited: v => GlassConfig.setParam("rimIntensity", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "rimIntensity")
                            }
                            SliderRow {
                                label: "Liquid Inner Shading"
                                value: settingsWin._glassVal("innerShading", 0.10)
                                minValue: 0; maxValue: 0.5; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("innerShading")
                                onValueEdited: v => GlassConfig.setParam("innerShading", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "innerShading")
                            }
                            SliderRow {
                                label: "Liquid Top Reflection"
                                value: settingsWin._glassVal("topReflection", 0.28)
                                minValue: 0; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("topReflection")
                                onValueEdited: v => GlassConfig.setParam("topReflection", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "topReflection")
                            }
                            SliderRow {
                                label: "Fresnel Rim"
                                value: settingsWin._glassVal("fresnel", 0.04)
                                minValue: 0; maxValue: 0.4; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("fresnel")
                                onValueEdited: v => GlassConfig.setParam("fresnel", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "fresnel")
                            }
                            SliderRow {
                                label: "Bottom Caustic"
                                value: settingsWin._glassVal("caustic", 0.08)
                                minValue: 0; maxValue: 0.4; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("caustic")
                                onValueEdited: v => GlassConfig.setParam("caustic", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "caustic")
                            }
                            SliderRow {
                                label: "Diagonal Bezel Shine"
                                value: settingsWin._glassVal("bezelShine", 0.18)
                                minValue: 0; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("bezelShine")
                                onValueEdited: v => GlassConfig.setParam("bezelShine", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "bezelShine")
                            }
                            SliderRow {
                                label: "M3 Accent Rim"
                                value: settingsWin._glassVal("accentRim", 0.16)
                                minValue: 0; maxValue: 0.5; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("accentRim")
                                onValueEdited: v => GlassConfig.setParam("accentRim", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "accentRim")
                            }
                            ToggleRow {
                                label: "Curved Rim Mirroring"
                                checked: !!settingsWin._glassVal("mirrorEnabled", true)
                                overridden: settingsWin._glassHasOverride("mirrorEnabled")
                                onToggled: v => GlassConfig.setParam("mirrorEnabled", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "mirrorEnabled")
                            }
                            SliderRow {
                                label: "Mirror Rim Line"
                                value: settingsWin._glassVal("mirrorLine", 1.0)
                                minValue: 0; maxValue: 1.5; stepSize: 0.05; decimals: 2
                                overridden: settingsWin._glassHasOverride("mirrorLine")
                                onValueEdited: v => GlassConfig.setParam("mirrorLine", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "mirrorLine")
                            }
                            SliderRow {
                                label: "Mirror Band"
                                value: settingsWin._glassVal("mirrorBand", 0.70)
                                minValue: 0; maxValue: 1.5; stepSize: 0.05; decimals: 2
                                overridden: settingsWin._glassHasOverride("mirrorBand")
                                onValueEdited: v => GlassConfig.setParam("mirrorBand", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "mirrorBand")
                            }
                            SliderRow {
                                label: "Mirror Reach"
                                value: settingsWin._glassVal("mirrorReach", 56)
                                minValue: 12; maxValue: 96; stepSize: 2; decimals: 0; suffix: " px"
                                overridden: settingsWin._glassHasOverride("mirrorReach")
                                onValueEdited: v => GlassConfig.setParam("mirrorReach", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "mirrorReach")
                            }
                            SliderRow {
                                label: "Mirror Gain"
                                value: settingsWin._glassVal("mirrorGain", 1.8)
                                minValue: 0; maxValue: 3.0; stepSize: 0.05; decimals: 2
                                overridden: settingsWin._glassHasOverride("mirrorGain")
                                onValueEdited: v => GlassConfig.setParam("mirrorGain", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "mirrorGain")
                            }
                        }

                        SectionCard {
                            title: "Time-of-Day Celestial Lighting (" + GlassConfig.celestialPhase + ")"
                            icon: "wb_sunny"

                            ToggleRow {
                                label: "Positional Sun & Moon Lighting"
                                checked: !!settingsWin._glassVal("timeOfDayEnabled", true)
                                overridden: settingsWin._glassHasOverride("timeOfDayEnabled")
                                onToggled: v => GlassConfig.setParam("timeOfDayEnabled", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "timeOfDayEnabled")
                            }
                            ToggleRow {
                                label: "Lock Manual Hour (Preview)"
                                desc: GlassConfig.timeOfDayOverrideHour >= 0 ? ("Locked at " + GlassConfig.timeOfDayOverrideHour.toFixed(1) + "h") : "Following live system clock"
                                checked: GlassConfig.timeOfDayOverrideHour >= 0
                                onToggled: v => GlassConfig.setParam("timeOfDayOverrideHour", v ? 12.0 : -1, "dark")
                            }
                            SliderRow {
                                visible: GlassConfig.timeOfDayOverrideHour >= 0
                                label: "Preview Hour"
                                value: Math.max(0, GlassConfig.timeOfDayOverrideHour)
                                minValue: 0; maxValue: 24; stepSize: 0.2; decimals: 1; suffix: " h"
                                onValueEdited: v => GlassConfig.setParam("timeOfDayOverrideHour", v, "dark")
                            }
                            SliderRow {
                                label: "Light Elevation (Z)"
                                value: GlassConfig.timeOfDayLightElevation
                                minValue: 0.15; maxValue: 2.0; stepSize: 0.05; decimals: 2
                                onValueEdited: v => GlassConfig.setParam("timeOfDayLightElevation", v, "dark")
                            }
                            SliderRow {
                                label: "Color Temperature Strength"
                                value: settingsWin._glassVal("timeOfDayColorStrength", 0.35)
                                minValue: 0; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                overridden: settingsWin._glassHasOverride("timeOfDayColorStrength")
                                onValueEdited: v => GlassConfig.setParam("timeOfDayColorStrength", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "timeOfDayColorStrength")
                            }
                            SliderRow {
                                label: "Night Moonlight Intensity"
                                value: GlassConfig.timeOfDayNightIntensity
                                minValue: 0.2; maxValue: 1.2; stepSize: 0.02; decimals: 2
                                onValueEdited: v => GlassConfig.setParam("timeOfDayNightIntensity", v, "dark")
                            }
                            ToggleRow {
                                label: "Dynamic Shadow Shift"
                                checked: !!settingsWin._glassVal("timeOfDayDynamicShadow", true)
                                overridden: settingsWin._glassHasOverride("timeOfDayDynamicShadow")
                                onToggled: v => GlassConfig.setParam("timeOfDayDynamicShadow", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "timeOfDayDynamicShadow")
                            }
                        }

                        SectionCard {
                            title: "Bouncy Motion & Press Glow"
                            icon: "auto_awesome"

                            ToggleRow {
                                label: "Bouncy Spring Physics"
                                checked: !!settingsWin._glassVal("bouncy", true)
                                overridden: settingsWin._glassHasOverride("bouncy")
                                onToggled: v => GlassConfig.setParam("bouncy", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "bouncy")
                            }
                            SliderRow {
                                label: "Bounce Intensity"
                                value: settingsWin._glassVal("bounceIntensity", 1.0)
                                minValue: 0; maxValue: 1.5; stepSize: 0.05; decimals: 2
                                overridden: settingsWin._glassHasOverride("bounceIntensity")
                                onValueEdited: v => GlassConfig.setParam("bounceIntensity", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "bounceIntensity")
                            }
                            ToggleRow {
                                label: "Press Internal Glow"
                                checked: !!settingsWin._glassVal("pressGlow", true)
                                overridden: settingsWin._glassHasOverride("pressGlow")
                                onToggled: v => GlassConfig.setParam("pressGlow", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "pressGlow")
                            }
                            SliderRow {
                                label: "Press Glow Strength"
                                value: settingsWin._glassVal("pressGlowStrength", 1.0)
                                minValue: 0; maxValue: 2.0; stepSize: 0.05; decimals: 2
                                overridden: settingsWin._glassHasOverride("pressGlowStrength")
                                onValueEdited: v => GlassConfig.setParam("pressGlowStrength", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "pressGlowStrength")
                            }
                            SliderRow {
                                label: "Press Point Light"
                                value: settingsWin._glassVal("pressLightStrength", 0.18)
                                minValue: 0; maxValue: 0.5; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("pressLightStrength")
                                onValueEdited: v => GlassConfig.setParam("pressLightStrength", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "pressLightStrength")
                            }
                            ToggleRow {
                                label: "Elastic Gel Pull on Interactive Cards"
                                checked: !!settingsWin._glassVal("pullEnabled", true)
                                overridden: settingsWin._glassHasOverride("pullEnabled")
                                onToggled: v => GlassConfig.setParam("pullEnabled", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "pullEnabled")
                            }
                        }

                        SectionCard {
                            title: "Drop Shadow & Debug"
                            icon: "contrast"

                            SliderRow {
                                label: "Shadow Opacity"
                                value: settingsWin._glassVal("shadowOpacity", 0.22)
                                minValue: 0; maxValue: 0.6; stepSize: 0.01; decimals: 2
                                overridden: settingsWin._glassHasOverride("shadowOpacity")
                                onValueEdited: v => GlassConfig.setParam("shadowOpacity", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "shadowOpacity")
                            }
                            SliderRow {
                                label: "Shadow Blur"
                                value: settingsWin._glassVal("shadowBlur", 24)
                                minValue: 2; maxValue: 64; stepSize: 1; decimals: 0; suffix: " px"
                                overridden: settingsWin._glassHasOverride("shadowBlur")
                                onValueEdited: v => GlassConfig.setParam("shadowBlur", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "shadowBlur")
                            }
                            SliderRow {
                                label: "Shadow Offset Y"
                                value: settingsWin._glassVal("shadowOffsetY", 8)
                                minValue: 0; maxValue: 32; stepSize: 1; decimals: 0; suffix: " px"
                                overridden: settingsWin._glassHasOverride("shadowOffsetY")
                                onValueEdited: v => GlassConfig.setParam("shadowOffsetY", v, settingsWin.glassMode)
                                onResetOverride: GlassConfig.clearOverride(settingsWin.glassMode, "shadowOffsetY")
                            }
                            SliderRow {
                                label: "Shader Debug Step (9 = Final)"
                                value: GlassConfig.step
                                minValue: 0; maxValue: 9; stepSize: 1; decimals: 0
                                onValueEdited: v => GlassConfig.setParam("step", v, "dark")
                            }
                        }
                    }

                    // =========================================================
                    // TAB 3: WAYFIRE COMPOSITOR (wayfire.ini LIVE RELOAD)
                    // =========================================================
                    ColumnLayout {
                        visible: settingsWin.activeTab === "wayfire"
                        Layout.fillWidth: true
                        spacing: 12

                        SectionCard {
                            title: "Window Decoration ([decoration])"
                            icon: "title"

                            SliderRow {
                                label: "Titlebar Height"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["decoration.title_height"] : 34
                                minValue: 22; maxValue: 52; stepSize: 1; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setWf("decoration", "title_height", Math.round(v), "decoration.title_height", Math.round(v))
                            }
                            SliderRow {
                                label: "Border Size"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["decoration.border_size"] : 2
                                minValue: 0; maxValue: 8; stepSize: 1; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setWf("decoration", "border_size", Math.round(v), "decoration.border_size", Math.round(v))
                            }
                            TextFieldRow {
                                label: "Title Font"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["decoration.font"] : "Adwaita Sans"
                                onTextCommitted: t => settingsWin.setWf("decoration", "font", t, "decoration.font", t)
                            }
                            ChoiceRow {
                                label: "Button Order"
                                currentValue: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["decoration.button_order"] : "minimize maximize close"
                                choices: [
                                    { label: "Min · Max · Close", value: "minimize maximize close" },
                                    { label: "Close · Min · Max", value: "close minimize maximize" },
                                    { label: "Close Only", value: "close" }
                                ]
                                onSelected: v => settingsWin.setWf("decoration", "button_order", v, "decoration.button_order", v)
                            }
                            TextFieldRow {
                                label: "Active Color (#rrggbbaa)"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["decoration.active_color"] : "#161923f2"
                                onTextCommitted: t => settingsWin.setWf("decoration", "active_color", t.replace(/^#/, "\\#"), "decoration.active_color", t)
                            }
                            TextFieldRow {
                                label: "Inactive Color (#rrggbbaa)"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["decoration.inactive_color"] : "#10121ae6"
                                onTextCommitted: t => settingsWin.setWf("decoration", "inactive_color", t.replace(/^#/, "\\#"), "decoration.inactive_color", t)
                            }
                            TextFieldRow {
                                label: "Font Color (#rrggbbaa)"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["decoration.font_color"] : "#f4f6fbff"
                                onTextCommitted: t => settingsWin.setWf("decoration", "font_color", t.replace(/^#/, "\\#"), "decoration.font_color", t)
                            }
                        }

                        SectionCard {
                            title: "Compositor Kawase Blur ([blur])"
                            icon: "lens_blur"

                            SliderRow {
                                label: "Kawase Offset"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["blur.kawase_offset"] : 2.0
                                minValue: 0.5; maxValue: 8.0; stepSize: 0.1; decimals: 1
                                onValueEdited: v => settingsWin.setWf("blur", "kawase_offset", v.toFixed(1), "blur.kawase_offset", v)
                            }
                            SliderRow {
                                label: "Kawase Degrade"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["blur.kawase_degrade"] : 2
                                minValue: 1; maxValue: 6; stepSize: 1; decimals: 0
                                onValueEdited: v => settingsWin.setWf("blur", "kawase_degrade", Math.round(v), "blur.kawase_degrade", Math.round(v))
                            }
                            SliderRow {
                                label: "Kawase Iterations"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["blur.kawase_iterations"] : 3
                                minValue: 1; maxValue: 6; stepSize: 1; decimals: 0
                                onValueEdited: v => settingsWin.setWf("blur", "kawase_iterations", Math.round(v), "blur.kawase_iterations", Math.round(v))
                            }
                            SliderRow {
                                label: "Blur Saturation"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["blur.saturation"] : 1.18
                                minValue: 0.5; maxValue: 2.0; stepSize: 0.02; decimals: 2
                                onValueEdited: v => settingsWin.setWf("blur", "saturation", v.toFixed(2), "blur.saturation", v)
                            }
                        }

                        SectionCard {
                            title: "Animations ([animate])"
                            icon: "animation"

                            ChoiceRow {
                                label: "Open Animation"
                                currentValue: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["animate.open_animation"] : "mg_open"
                                choices: [
                                    { label: "Material Glass", value: "mg_open" },
                                    { label: "Zoom", value: "zoom" },
                                    { label: "Fade", value: "fade" },
                                    { label: "Fire", value: "fire" },
                                    { label: "None", value: "none" }
                                ]
                                onSelected: v => settingsWin.setWf("animate", "open_animation", v, "animate.open_animation", v)
                            }
                            ChoiceRow {
                                label: "Close Animation"
                                currentValue: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["animate.close_animation"] : "mg_close"
                                choices: [
                                    { label: "Material Glass", value: "mg_close" },
                                    { label: "Zoom", value: "zoom" },
                                    { label: "Fade", value: "fade" },
                                    { label: "Fire", value: "fire" },
                                    { label: "None", value: "none" }
                                ]
                                onSelected: v => settingsWin.setWf("animate", "close_animation", v, "animate.close_animation", v)
                            }
                            ChoiceRow {
                                label: "Minimize Animation"
                                currentValue: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["animate.minimize_animation"] : "mg_minimize"
                                choices: [
                                    { label: "Material Glass", value: "mg_minimize" },
                                    { label: "Squeezimize", value: "squeezimize" },
                                    { label: "Zoom", value: "zoom" },
                                    { label: "None", value: "none" }
                                ]
                                onSelected: v => settingsWin.setWf("animate", "minimize_animation", v, "animate.minimize_animation", v)
                            }
                            SliderRow {
                                label: "Animation Duration"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["animate.duration_ms"] : 260
                                minValue: 80; maxValue: 600; stepSize: 10; decimals: 0; suffix: " ms"
                                onValueEdited: v => settingsWin.setWf("animate", "duration", Math.round(v) + "ms sigmoid", "animate.duration_ms", Math.round(v))
                            }
                            SliderRow {
                                label: "Overlay Fade Duration"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["animate.fade_duration_ms"] : 180
                                minValue: 60; maxValue: 400; stepSize: 10; decimals: 0; suffix: " ms"
                                onValueEdited: v => settingsWin.setWf("animate", "fade_duration", Math.round(v) + "ms sigmoid", "animate.fade_duration_ms", Math.round(v))
                            }
                        }

                        SectionCard {
                            title: "Alt+Tab Switcher ([mg-switcher])"
                            icon: "view_carousel"

                            SliderRow {
                                label: "Overlay Reveal Delay"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["mg-switcher.overlay_delay_ms"] : 150
                                minValue: 0; maxValue: 500; stepSize: 10; decimals: 0; suffix: " ms"
                                onValueEdited: v => settingsWin.setWf("mg-switcher", "overlay_delay_ms", Math.round(v), "mg-switcher.overlay_delay_ms", Math.round(v))
                            }
                            ToggleRow {
                                label: "Include Minimized Windows"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["mg-switcher.include_minimized"] : true
                                onToggled: v => settingsWin.setWf("mg-switcher", "include_minimized", v ? "true" : "false", "mg-switcher.include_minimized", v)
                            }
                            ToggleRow {
                                label: "Switch Across All Workspaces"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["mg-switcher.all_workspaces"] : false
                                onToggled: v => settingsWin.setWf("mg-switcher", "all_workspaces", v ? "true" : "false", "mg-switcher.all_workspaces", v)
                            }
                        }

                        SectionCard {
                            title: "Display, Overview & Idle"
                            icon: "monitor"

                            ChoiceRow {
                                label: "Display Scale"
                                currentValue: settingsWin.externalRev >= 0 ? String(settingsWin.wfConfig["output.scale"]) : "1.25"
                                choices: [
                                    { label: "1.0x", value: "1" },
                                    { label: "1.25x", value: "1.25" },
                                    { label: "1.5x", value: "1.5" },
                                    { label: "1.75x", value: "1.75" },
                                    { label: "2.0x", value: "2" }
                                ]
                                onSelected: v => settingsWin.setWf("output:*", "scale", v, "output.scale", parseFloat(v))
                            }
                            SliderRow {
                                label: "Expo Workspace Gap"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["expo.offset"] : 16
                                minValue: 0; maxValue: 48; stepSize: 2; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setWf("expo", "offset", Math.round(v), "expo.offset", Math.round(v))
                            }
                            SliderRow {
                                label: "Expo Inactive Brightness"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["expo.inactive_brightness"] : 0.72
                                minValue: 0.3; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                onValueEdited: v => settingsWin.setWf("expo", "inactive_brightness", v.toFixed(2), "expo.inactive_brightness", v)
                            }
                            SliderRow {
                                label: "Scale Window Spacing"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["scale.spacing"] : 44
                                minValue: 12; maxValue: 80; stepSize: 2; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setWf("scale", "spacing", Math.round(v), "scale.spacing", Math.round(v))
                            }
                            SliderRow {
                                label: "Scale Outer Margin"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["scale.outer_margin"] : 48
                                minValue: 12; maxValue: 96; stepSize: 2; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setWf("scale", "outer_margin", Math.round(v), "scale.outer_margin", Math.round(v))
                            }
                            SliderRow {
                                label: "Scale Inactive Alpha"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["scale.inactive_alpha"] : 0.85
                                minValue: 0.4; maxValue: 1.0; stepSize: 0.05; decimals: 2
                                onValueEdited: v => settingsWin.setWf("scale", "inactive_alpha", v.toFixed(2), "scale.inactive_alpha", v)
                            }
                            ToggleRow {
                                label: "Scale Include Minimized"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["scale.include_minimized"] : true
                                onToggled: v => settingsWin.setWf("scale", "include_minimized", v ? "true" : "false", "scale.include_minimized", v)
                            }
                            SliderRow {
                                label: "Workspace Switch Gap"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["vswitch.gap"] : 24
                                minValue: 0; maxValue: 64; stepSize: 2; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setWf("vswitch", "gap", Math.round(v), "vswitch.gap", Math.round(v))
                            }
                            ToggleRow {
                                label: "Workspace Switch Wraparound"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["vswitch.wraparound"] : false
                                onToggled: v => settingsWin.setWf("vswitch", "wraparound", v ? "true" : "false", "vswitch.wraparound", v)
                            }
                            SliderRow {
                                label: "Screensaver Timeout"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["idle.screensaver_timeout"] : 300
                                minValue: 0; maxValue: 1800; stepSize: 30; decimals: 0; suffix: " s"
                                onValueEdited: v => settingsWin.setWf("idle", "screensaver_timeout", Math.round(v), "idle.screensaver_timeout", Math.round(v))
                            }
                            SliderRow {
                                label: "DPMS Screen Off Timeout"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["idle.dpms_timeout"] : 600
                                minValue: 0; maxValue: 3600; stepSize: 60; decimals: 0; suffix: " s"
                                onValueEdited: v => settingsWin.setWf("idle", "dpms_timeout", Math.round(v), "idle.dpms_timeout", Math.round(v))
                            }
                        }

                        SectionCard {
                            title: "Input & Touchpad ([input])"
                            icon: "touch_app"

                            ToggleRow {
                                label: "Tap to Click"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["input.tap_to_click"] : true
                                onToggled: v => settingsWin.setWf("input", "tap_to_click", v ? "true" : "false", "input.tap_to_click", v)
                            }
                            ToggleRow {
                                label: "Tap and Drag"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["input.tap_and_drag"] : true
                                onToggled: v => settingsWin.setWf("input", "tap_and_drag", v ? "true" : "false", "input.tap_and_drag", v)
                            }
                            ToggleRow {
                                label: "Touchpad Natural Scroll"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["input.natural_scroll"] : true
                                onToggled: v => settingsWin.setWf("input", "natural_scroll", v ? "true" : "false", "input.natural_scroll", v)
                            }
                            ToggleRow {
                                label: "Mouse Natural Scroll"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["input.mouse_natural_scroll"] : false
                                onToggled: v => settingsWin.setWf("input", "mouse_natural_scroll", v ? "true" : "false", "input.mouse_natural_scroll", v)
                            }
                            ToggleRow {
                                label: "Disable Touchpad While Typing"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.wfConfig["input.disable_touchpad_while_typing"] : true
                                onToggled: v => settingsWin.setWf("input", "disable_touchpad_while_typing", v ? "true" : "false", "input.disable_touchpad_while_typing", v)
                            }
                            SliderRow {
                                label: "Gesture Sensitivity"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["input.gesture_sensitivity"] : 1.15
                                minValue: 0.5; maxValue: 2.5; stepSize: 0.05; decimals: 2
                                onValueEdited: v => settingsWin.setWf("input", "gesture_sensitivity", v.toFixed(2), "input.gesture_sensitivity", v)
                            }
                            SliderRow {
                                label: "Touchpad Scroll Speed"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["input.touchpad_scroll_speed"] : 1.0
                                minValue: 0.3; maxValue: 3.0; stepSize: 0.1; decimals: 1
                                onValueEdited: v => settingsWin.setWf("input", "touchpad_scroll_speed", v.toFixed(1), "input.touchpad_scroll_speed", v)
                            }
                            SliderRow {
                                label: "Cursor Size"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["input.cursor_size"] : 24
                                minValue: 16; maxValue: 48; stepSize: 2; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setWf("input", "cursor_size", Math.round(v), "input.cursor_size", Math.round(v))
                            }
                            SliderRow {
                                label: "Keyboard Repeat Delay"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["input.kb_repeat_delay"] : 320
                                minValue: 150; maxValue: 600; stepSize: 10; decimals: 0; suffix: " ms"
                                onValueEdited: v => settingsWin.setWf("input", "kb_repeat_delay", Math.round(v), "input.kb_repeat_delay", Math.round(v))
                            }
                            SliderRow {
                                label: "Keyboard Repeat Rate"
                                value: settingsWin.externalRev >= 0 ? settingsWin.wfConfig["input.kb_repeat_rate"] : 38
                                minValue: 15; maxValue: 80; stepSize: 1; decimals: 0; suffix: " /s"
                                onValueEdited: v => settingsWin.setWf("input", "kb_repeat_rate", Math.round(v), "input.kb_repeat_rate", Math.round(v))
                            }
                        }

                        // Quick launchers for full WCM / System Settings
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Theme.radiusPill
                                color: wcmM.containsMouse ? Theme.accentSoft : Theme.glassTile
                                border.width: 1
                                border.color: wcmM.containsMouse ? Theme.accentBorder : Theme.glassBorder

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    MaterialIcon { icon: "tune"; size: 15; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                                    Text { text: "Open Wayfire Config Manager (WCM)"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                                }
                                MouseArea {
                                    id: wcmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { ShellState.closePopovers(); Quickshell.execDetached(["wcm"]); }
                                }
                            }
                        }
                    }

                    // =========================================================
                    // TAB 4: LOCK SCREEN (hyprlock.conf)
                    // =========================================================
                    ColumnLayout {
                        visible: settingsWin.activeTab === "lock"
                        Layout.fillWidth: true
                        spacing: 12

                        SectionCard {
                            title: "Material Glass Lock Screen & Idle Auto-Lock"
                            icon: "bedtime"

                            ToggleRow {
                                label: "Auto-Lock on Idle"
                                desc: "Automatically show the Material Glass lock screen after inactivity (before DPMS screen-off)"
                                checked: ShellConfig.idleAutoLockEnabled
                                onToggled: v => ShellConfig.setSetting("idleAutoLockEnabled", v)
                            }
                            SliderRow {
                                label: "Auto-Lock Timeout"
                                value: ShellConfig.idleLockTimeout
                                minValue: 30; maxValue: 1800; stepSize: 30; decimals: 0; suffix: " s"
                                onValueEdited: v => ShellConfig.setSetting("idleLockTimeout", Math.round(v))
                            }
                            SliderRow {
                                label: "Idle Unlock Grace Period"
                                value: ShellConfig.idleLockGraceSec
                                minValue: 0; maxValue: 15; stepSize: 1; decimals: 0; suffix: " s"
                                onValueEdited: v => ShellConfig.setSetting("idleLockGraceSec", Math.round(v))
                            }
                            ToggleRow {
                                label: "Respect Media / Fullscreen Inhibitors"
                                desc: "Skip auto-lock while apps inhibit idle (e.g. video playback)"
                                checked: ShellConfig.idleRespectInhibitors
                                onToggled: v => ShellConfig.setSetting("idleRespectInhibitors", v)
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            radius: Theme.radiusPill
                            color: mgLockTestM.containsMouse ? Theme.accentSoft : Theme.glassTile
                            border.width: 1
                            border.color: mgLockTestM.containsMouse ? Theme.accentBorder : Theme.glassBorder

                            Row {
                                anchors.centerIn: parent
                                spacing: 6
                                MaterialIcon { icon: "lock"; size: 15; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                                Text { text: "Test Material Glass Lock Screen"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea {
                                id: mgLockTestM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: LockState.lock(false)
                            }
                        }

                        SectionCard {
                            title: "Hyprlock Fallback (General)"
                            icon: "lock"

                            SliderRow {
                                label: "Unlock Grace Period"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["general.grace"] : 2
                                minValue: 0; maxValue: 15; stepSize: 1; decimals: 0; suffix: " s"
                                onValueEdited: v => settingsWin.setHl("general", "grace", Math.round(v), "general.grace", Math.round(v))
                            }
                            ToggleRow {
                                label: "Hide Cursor"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.hlConfig["general.hide_cursor"] : false
                                onToggled: v => settingsWin.setHl("general", "hide_cursor", v ? "true" : "false", "general.hide_cursor", v)
                            }
                            ToggleRow {
                                label: "Disable Fade-In"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.hlConfig["general.no_fade_in"] : false
                                onToggled: v => settingsWin.setHl("general", "no_fade_in", v ? "true" : "false", "general.no_fade_in", v)
                            }
                        }

                        SectionCard {
                            title: "Blurred Screenshot Background"
                            icon: "blur_on"

                            SliderRow {
                                label: "Blur Passes"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["background.blur_passes"] : 4
                                minValue: 0; maxValue: 8; stepSize: 1; decimals: 0
                                onValueEdited: v => settingsWin.setHl("background", "blur_passes", Math.round(v), "background.blur_passes", Math.round(v))
                            }
                            SliderRow {
                                label: "Blur Size"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["background.blur_size"] : 7
                                minValue: 1; maxValue: 16; stepSize: 1; decimals: 0
                                onValueEdited: v => settingsWin.setHl("background", "blur_size", Math.round(v), "background.blur_size", Math.round(v))
                            }
                            SliderRow {
                                label: "Film Grain Noise"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["background.noise"] : 0.012
                                minValue: 0; maxValue: 0.08; stepSize: 0.002; decimals: 3
                                onValueEdited: v => settingsWin.setHl("background", "noise", v.toFixed(3), "background.noise", v)
                            }
                            SliderRow {
                                label: "Contrast"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["background.contrast"] : 0.92
                                minValue: 0.5; maxValue: 1.5; stepSize: 0.02; decimals: 2
                                onValueEdited: v => settingsWin.setHl("background", "contrast", v.toFixed(2), "background.contrast", v)
                            }
                            SliderRow {
                                label: "Brightness"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["background.brightness"] : 0.72
                                minValue: 0.3; maxValue: 1.2; stepSize: 0.02; decimals: 2
                                onValueEdited: v => settingsWin.setHl("background", "brightness", v.toFixed(2), "background.brightness", v)
                            }
                            SliderRow {
                                label: "Vibrancy"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["background.vibrancy"] : 0.22
                                minValue: 0; maxValue: 1.0; stepSize: 0.02; decimals: 2
                                onValueEdited: v => settingsWin.setHl("background", "vibrancy", v.toFixed(2), "background.vibrancy", v)
                            }
                        }

                        SectionCard {
                            title: "Password Input Field"
                            icon: "password"

                            SliderRow {
                                label: "Corner Rounding"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["input-field.rounding"] : 21
                                minValue: 0; maxValue: 30; stepSize: 1; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setHl("input-field", "rounding", Math.round(v), "input-field.rounding", Math.round(v))
                            }
                            SliderRow {
                                label: "Outline Thickness"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["input-field.outline_thickness"] : 1
                                minValue: 0; maxValue: 4; stepSize: 1; decimals: 0; suffix: " px"
                                onValueEdited: v => settingsWin.setHl("input-field", "outline_thickness", Math.round(v), "input-field.outline_thickness", Math.round(v))
                            }
                            SliderRow {
                                label: "Dots Size"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["input-field.dots_size"] : 0.24
                                minValue: 0.15; maxValue: 0.45; stepSize: 0.01; decimals: 2
                                onValueEdited: v => settingsWin.setHl("input-field", "dots_size", v.toFixed(2), "input-field.dots_size", v)
                            }
                            SliderRow {
                                label: "Dots Spacing"
                                value: settingsWin.externalRev >= 0 ? settingsWin.hlConfig["input-field.dots_spacing"] : 0.26
                                minValue: 0.10; maxValue: 0.60; stepSize: 0.02; decimals: 2
                                onValueEdited: v => settingsWin.setHl("input-field", "dots_spacing", v.toFixed(2), "input-field.dots_spacing", v)
                            }
                            ToggleRow {
                                label: "Fade When Empty"
                                checked: settingsWin.externalRev >= 0 ? !!settingsWin.hlConfig["input-field.fade_on_empty"] : false
                                onToggled: v => settingsWin.setHl("input-field", "fade_on_empty", v ? "true" : "false", "input-field.fade_on_empty", v)
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            radius: Theme.radiusPill
                            color: lockTestM.containsMouse ? Theme.accentSoft : Theme.glassTile
                            border.width: 1
                            border.color: lockTestM.containsMouse ? Theme.accentBorder : Theme.glassBorder

                            Row {
                                anchors.centerIn: parent
                                spacing: 6
                                MaterialIcon { icon: "lock"; size: 15; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                                Text { text: "Test Lock Screen (Hyprlock)"; font.family: Theme.fontSans; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textPrimary; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea {
                                id: lockTestM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { ShellState.closePopovers(); Quickshell.execDetached(["hyprlock"]); }
                            }
                        }
                    }
                }
            }
        }
    }
}
