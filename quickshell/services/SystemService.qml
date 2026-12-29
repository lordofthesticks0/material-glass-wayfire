pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.Mpris

Singleton {
    id: root

    // Live system clock (plus minute-quantized timestamp so minute-granularity bindings only fire 1x/min)
    SystemClock {
        id: sysClock
        precision: SystemClock.Seconds
    }
    readonly property date now: sysClock.date
    readonly property real nowMinuteMs: Math.floor(sysClock.date.getTime() / 60000) * 60000

    // PipeWire Audio (Sinks + Source)
    readonly property var audioSinks: {
        const nodes = (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (n && n.audio && n.isSink && !n.isStream) {
                out.push(n);
            }
        }
        return out;
    }

    PwObjectTracker {
        objects: {
            const list = [];
            if (Pipewire.defaultAudioSink) list.push(Pipewire.defaultAudioSink);
            if (Pipewire.defaultAudioSource) list.push(Pipewire.defaultAudioSource);
            const sinks = root.audioSinks;
            for (let i = 0; i < sinks.length; i++) {
                if (list.indexOf(sinks[i]) === -1) list.push(sinks[i]);
            }
            return list;
        }
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property string activeSinkLabel: audioSinkLabel(sink)
    readonly property real volume: (sink && sink.audio && typeof sink.audio.volume === "number")
        ? Math.max(0, Math.min(1.25, sink.audio.volume))
        : 0.5
    readonly property bool muted: (sink && sink.audio) ? !!sink.audio.muted : false

    function audioSinkLabel(node) {
        if (!node) return "No Output";
        const raw = (node.description && node.description.trim() !== "")
            ? node.description
            : ((node.nickname && node.nickname.trim() !== "") ? node.nickname : (node.name || "Audio Output"));
        return raw.replace(/\s+/g, " ").trim();
    }

    function audioSinkIcon(node) {
        if (!node) return "volume_up";
        const props = node.properties || {};
        const bus = String(props["device.bus"] || "").toLowerCase();
        const form = String(props["device.form-factor"] || "").toLowerCase();
        const iconName = String(props["device.icon-name"] || "").toLowerCase();
        const hay = (String(node.name || "") + " " + String(node.description || "") + " " + iconName + " " + form).toLowerCase();
        if (bus === "bluetooth" || hay.indexOf("bluez") !== -1 || hay.indexOf("headphone") !== -1 || hay.indexOf("headset") !== -1 || hay.indexOf("earbud") !== -1 || hay.indexOf("airpod") !== -1) {
            return "headphones";
        }
        if (hay.indexOf("hdmi") !== -1 || hay.indexOf("displayport") !== -1 || hay.indexOf("monitor") !== -1) {
            return "monitor";
        }
        if (bus === "usb" || hay.indexOf(".usb-") !== -1) {
            return "usb";
        }
        return "speaker";
    }

    function setDefaultAudioSink(node) {
        if (!node) return;
        Pipewire.preferredDefaultAudioSink = node;
    }

    readonly property var source: Pipewire.defaultAudioSource
    property bool _micMutedFallback: false
    readonly property real micVolume: (source && source.audio && typeof source.audio.volume === "number")
        ? Math.max(0, Math.min(1.0, source.audio.volume))
        : 0.5
    readonly property bool micMuted: (source && source.audio) ? !!source.audio.muted : _micMutedFallback

    signal micOsdReady(bool muted, real volume)

    function setVolume(val) {
        const clamped = Math.max(0, Math.min(1.25, val));
        if (sink && sink.audio) {
            sink.audio.volume = clamped;
            if (clamped > 0 && sink.audio.muted) sink.audio.muted = false;
        } else {
            Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", clamped.toFixed(2)]);
        }
    }

    function toggleMute() {
        if (sink && sink.audio) {
            sink.audio.muted = !sink.audio.muted;
        } else {
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]);
        }
    }

    function toggleMicMute() {
        if (source && source.audio) {
            source.audio.muted = !source.audio.muted;
        } else {
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]);
        }
    }

    function refreshMicForOsd() {
        if (micStateProc.running) micStateProc.running = false;
        micStateProc.running = true;
    }

    function volumeIcon() {
        if (muted || volume <= 0.005) return "volume_off";
        if (volume < 0.35) return "volume_down";
        return "volume_up";
    }

    function micIcon() {
        return micMuted ? "mic_off" : "mic";
    }

    Process {
        id: micStateProc
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.trim();
                if (!line) {
                    root.micOsdReady(root.micMuted, root.micVolume);
                    return;
                }
                const isMuted = line.indexOf("[MUTED]") !== -1;
                const m = line.match(/Volume:\s*([0-9.]+)/);
                const vol = m ? Math.max(0, Math.min(1, parseFloat(m[1]))) : root.micVolume;
                root._micMutedFallback = isMuted;
                root.micOsdReady(isMuted, isNaN(vol) ? root.micVolume : vol);
            }
        }
    }

    // Screen Brightness
    property real brightness: 0.7
    property bool hasBacklight: true

    function refreshBrightness() {
        brightReadProc.running = true;
    }

    function setBrightness(val) {
        const clamped = Math.max(0.05, Math.min(1.0, val));
        brightness = clamped;
        const pct = Math.round(clamped * 100);
        brightSetProc.command = ["brightnessctl", "set", pct + "%", "-q"];
        brightSetProc.running = true;
    }

    Process {
        id: brightReadProc
        command: ["sh", "-c", "brightnessctl -m 2>/dev/null | head -n 1"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.trim();
                if (!line) { root.hasBacklight = false; return; }
                const parts = line.split(",");
                if (parts.length >= 4) {
                    const pct = parseFloat(parts[3].replace("%", ""));
                    if (!isNaN(pct)) {
                        root.brightness = Math.max(0, Math.min(1, pct / 100.0));
                        root.hasBacklight = true;
                    }
                }
            }
        }
    }

    Process {
        id: brightSetProc
    }

    // Keyboard Backlight (event-driven sysfs brightness_hw_changed POLLPRI + UPower KbdBacklight D-Bus monitor)
    property bool hasKbdBacklight: false
    property int kbdBrightness: 0
    property int kbdMaxBrightness: 2
    property bool _kbdMonitorAvailable: true
    readonly property real kbdBrightnessFraction: kbdMaxBrightness > 0
        ? Math.max(0, Math.min(1, kbdBrightness / kbdMaxBrightness))
        : 0.0

    signal kbdBacklightEvent(int level, int maxLevel)

    function kbdBrightnessIcon() {
        if (kbdBrightness <= 0) return "backlight_high_off";
        if (kbdMaxBrightness > 1 && kbdBrightness < kbdMaxBrightness) return "backlight_low";
        return "backlight_high";
    }

    function refreshKbdBrightness(emitOsd) {
        if (kbdBrightProc.running) {
            kbdBrightProc.write(emitOsd ? "osd\n" : "refresh\n");
        } else if (root._kbdMonitorAvailable) {
            kbdBrightProc.running = true;
        }
    }

    Process {
        id: kbdBrightProc
        stdinEnabled: true
        command: ["python3", "-u", "-c",
            "import glob, json, os, re, select, subprocess, sys, time\n" +
            "dirs = sorted(glob.glob('/sys/class/leds/*kbd_backlight*'))\n" +
            "led_dir = dirs[0] if dirs else ''\n" +
            "max_b = 0\n" +
            "def read_sysfs():\n" +
            "  if not led_dir: return None, None\n" +
            "  try:\n" +
            "    cur = int(open(os.path.join(led_dir, 'brightness')).read().strip())\n" +
            "    mx = int(open(os.path.join(led_dir, 'max_brightness')).read().strip())\n" +
            "    return cur, mx\n" +
            "  except Exception:\n" +
            "    return None, None\n" +
            "cur, mx = read_sysfs()\n" +
            "if cur is None or not mx:\n" +
            "  try:\n" +
            "    mx = int(subprocess.check_output(['busctl', '--system', 'call', 'org.freedesktop.UPower', '/org/freedesktop/UPower/KbdBacklight', 'org.freedesktop.UPower.KbdBacklight', 'GetMaxBrightness'], text=True, stderr=subprocess.DEVNULL, timeout=2).strip().split()[-1])\n" +
            "    cur = int(subprocess.check_output(['busctl', '--system', 'call', 'org.freedesktop.UPower', '/org/freedesktop/UPower/KbdBacklight', 'org.freedesktop.UPower.KbdBacklight', 'GetBrightness'], text=True, stderr=subprocess.DEVNULL, timeout=2).strip().split()[-1])\n" +
            "  except Exception:\n" +
            "    print(json.dumps({'has': False}), flush=True)\n" +
            "    sys.exit(127)\n" +
            "max_b = mx\n" +
            "print(json.dumps({'has': True, 'cur': cur, 'max': max_b, 'event': False}), flush=True)\n" +
            "poller = select.poll()\n" +
            "poller.register(sys.stdin.fileno(), select.POLLIN)\n" +
            "hw_fd = None\n" +
            "hw_path = os.path.join(led_dir, 'brightness_hw_changed') if led_dir else ''\n" +
            "if hw_path and os.path.exists(hw_path):\n" +
            "  try:\n" +
            "    hw_fd = os.open(hw_path, os.O_RDONLY)\n" +
            "    os.read(hw_fd, 32)\n" +
            "    poller.register(hw_fd, select.POLLPRI | select.POLLERR)\n" +
            "  except Exception:\n" +
            "    hw_fd = None\n" +
            "mon = None\n" +
            "mon_fd = None\n" +
            "try:\n" +
            "  mon = subprocess.Popen(['gdbus', 'monitor', '--system', '--dest', 'org.freedesktop.UPower', '--object-path', '/org/freedesktop/UPower/KbdBacklight'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)\n" +
            "  if mon.stdout:\n" +
            "    mon_fd = mon.stdout.fileno()\n" +
            "    poller.register(mon_fd, select.POLLIN)\n" +
            "except Exception:\n" +
            "  mon = None\n" +
            "last_cur = cur\n" +
            "last_ts = 0.0\n" +
            "def emit(val, force=False):\n" +
            "  global last_cur, last_ts\n" +
            "  now = time.monotonic()\n" +
            "  if not force and val == last_cur and (now - last_ts) < 0.22:\n" +
            "    return\n" +
            "  last_cur = val\n" +
            "  last_ts = now\n" +
            "  print(json.dumps({'has': True, 'cur': val, 'max': max_b, 'event': True}), flush=True)\n" +
            "try:\n" +
            "  while True:\n" +
            "    for fd, ev in poller.poll():\n" +
            "      if fd == sys.stdin.fileno():\n" +
            "        line = sys.stdin.readline()\n" +
            "        if line == '':\n" +
            "          sys.exit(0)\n" +
            "        c2, m2 = read_sysfs()\n" +
            "        if c2 is not None and m2:\n" +
            "          max_b = m2\n" +
            "          if line.strip() == 'osd':\n" +
            "            emit(c2, force=True)\n" +
            "          else:\n" +
            "            last_cur = c2\n" +
            "            print(json.dumps({'has': True, 'cur': c2, 'max': max_b, 'event': False}), flush=True)\n" +
            "      elif hw_fd is not None and fd == hw_fd:\n" +
            "        try:\n" +
            "          os.lseek(hw_fd, 0, os.SEEK_SET)\n" +
            "          raw = os.read(hw_fd, 32).decode().strip()\n" +
            "          if raw.isdigit():\n" +
            "            emit(int(raw))\n" +
            "          else:\n" +
            "            c2, _ = read_sysfs()\n" +
            "            if c2 is not None: emit(c2)\n" +
            "        except Exception:\n" +
            "          pass\n" +
            "      elif mon_fd is not None and fd == mon_fd:\n" +
            "        line = mon.stdout.readline()\n" +
            "        if line == '':\n" +
            "          poller.unregister(mon_fd)\n" +
            "          mon_fd = None\n" +
            "        elif 'BrightnessChanged' in line:\n" +
            "          m = re.search(r'\\((\\d+)[,)]', line)\n" +
            "          if m:\n" +
            "            emit(int(m.group(1)))\n" +
            "          else:\n" +
            "            c2, _ = read_sysfs()\n" +
            "            if c2 is not None: emit(c2)\n" +
            "finally:\n" +
            "  if hw_fd is not None:\n" +
            "    try: os.close(hw_fd)\n" +
            "    except Exception: pass\n" +
            "  if mon is not None:\n" +
            "    try: mon.terminate()\n" +
            "    except Exception: pass\n"
        ]
        running: root._kbdMonitorAvailable
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line.trim());
                    root.hasKbdBacklight = !!d.has;
                    if (!d.has) return;
                    if (typeof d.max === "number" && d.max > 0) root.kbdMaxBrightness = d.max;
                    if (typeof d.cur === "number") root.kbdBrightness = Math.max(0, Math.min(root.kbdMaxBrightness, d.cur));
                    if (d.event) {
                        root.kbdBacklightEvent(root.kbdBrightness, root.kbdMaxBrightness);
                    }
                } catch (e) {}
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 127) {
                root._kbdMonitorAvailable = false;
                root.hasKbdBacklight = false;
                return;
            }
            if (root._kbdMonitorAvailable) kbdBrightRestartTimer.restart();
        }
    }

    Timer {
        id: kbdBrightRestartTimer
        interval: 5000
        repeat: false
        onTriggered: {
            if (root._kbdMonitorAvailable && !kbdBrightProc.running) kbdBrightProc.running = true;
        }
    }

    // Battery & Power Profiles (UPower)
    readonly property var batteryDevice: UPower.displayDevice
    readonly property bool hasBattery: batteryDevice ? !!batteryDevice.isPresent : false
    readonly property real batteryPercent: batteryDevice ? Math.round((batteryDevice.percentage || 0) * 100) : 100
    readonly property bool batteryCharging: batteryDevice ? (batteryDevice.state === UPowerDeviceState.Charging || batteryDevice.state === UPowerDeviceState.FullyCharged) : false
    readonly property real batteryWatts: batteryDevice ? Math.abs(batteryDevice.changeRate || 0) : 0
    readonly property bool onBattery: UPower.onBattery

    function batteryIcon() {
        if (!hasBattery) return "power";
        if (batteryCharging) return "battery_charging_full";
        if (batteryPercent >= 95) return "battery_full";
        if (batteryPercent >= 80) return "battery_6_bar";
        if (batteryPercent >= 65) return "battery_5_bar";
        if (batteryPercent >= 50) return "battery_4_bar";
        if (batteryPercent >= 35) return "battery_3_bar";
        if (batteryPercent >= 20) return "battery_2_bar";
        if (batteryPercent >= 10) return "battery_1_bar";
        return "battery_alert";
    }

    readonly property string powerProfileName: {
        const p = PowerProfiles.profile;
        if (p === PowerProfile.PowerSaver) return "Power Saver";
        if (p === PowerProfile.Performance) return "Performance";
        return "Balanced";
    }

    function cyclePowerProfile() {
        const p = PowerProfiles.profile;
        if (p === PowerProfile.PowerSaver) {
            PowerProfiles.profile = PowerProfile.Balanced;
        } else if (p === PowerProfile.Balanced && PowerProfiles.hasPerformanceProfile) {
            PowerProfiles.profile = PowerProfile.Performance;
        } else {
            PowerProfiles.profile = PowerProfile.PowerSaver;
        }
    }

    // Networking & Wi-Fi
    readonly property bool wifiEnabled: Networking.wifiEnabled
    property string wifiSsid: ""
    property int wifiSignal: 0
    property bool ethernetConnected: false

    function toggleWifi() {
        Networking.wifiEnabled = !Networking.wifiEnabled;
        refreshNetwork();
    }

    function refreshNetwork() {
        if (netProc.running) {
            netProc.write("refresh\n");
        } else {
            netProc.running = true;
        }
    }

    function wifiIcon() {
        if (ethernetConnected) return "lan";
        if (!wifiEnabled) return "wifi_off";
        if (wifiSsid === "") return "wifi_find";
        if (wifiSignal >= 75) return "wifi";
        if (wifiSignal >= 45) return "wifi_2_bar";
        return "wifi_1_bar";
    }

    // Bluetooth
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: btAdapter ? !!btAdapter.enabled : false
    readonly property string btConnectedName: {
        const devs = Bluetooth.devices ? Bluetooth.devices.values : [];
        for (let i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].connected) return devs[i].name || devs[i].deviceName || "Connected";
        }
        return "";
    }

    function toggleBluetooth() {
        if (btAdapter) {
            btAdapter.enabled = !btAdapter.enabled;
        } else {
            Quickshell.execDetached(["bluetoothctl", "power", btEnabled ? "off" : "on"]);
        }
    }

    // Active MPRIS Player (filtered by ShellConfig.mediaAllowedPlayers; empty list = allow all)
    function _normPlayerKey(s) {
        return String(s || "").trim().toLowerCase().replace(/_/g, "-");
    }

    function _playerBusShort(dbusName) {
        return String(dbusName || "").trim().replace(/^org\.mpris\.MediaPlayer2\./i, "");
    }

    function mediaPlayerMatchIndex(player, allowedList) {
        if (!player) return -1;
        const id = _normPlayerKey(player.identity);
        const de = _normPlayerKey(player.desktopEntry);
        const bus = String(player.dbusName || "").trim().toLowerCase();
        const busShort = _normPlayerKey(_playerBusShort(bus));
        const busBase = busShort.split(".")[0];

        if (!allowedList || allowedList.length === 0) return 0;
        for (let i = 0; i < allowedList.length; i++) {
            const raw = String(allowedList[i] || "").trim().toLowerCase();
            if (raw === "") continue;
            if (raw === "*" || raw === "all") return 0;
            const tok = _normPlayerKey(raw);
            if ((id !== "" && id === tok)
                || (de !== "" && de === tok)
                || (bus !== "" && bus === raw)
                || (busShort !== "" && busShort === tok)
                || (busBase !== "" && busBase === tok)) {
                return i;
            }
        }
        return -1;
    }

    // Live detected MPRIS players for Settings UI chips & diagnostics
    readonly property var availableMediaPlayers: {
        const list = Mpris.players ? Mpris.players.values : [];
        const allowed = ShellConfig.mediaAllowedPlayers;
        const out = [];
        if (!list) return out;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!p) continue;
            const id = p.identity ? String(p.identity).trim() : "";
            const de = p.desktopEntry ? String(p.desktopEntry).trim() : "";
            const bus = p.dbusName ? String(p.dbusName).trim() : "";
            const busShort = _playerBusShort(bus);
            const busBase = busShort.split(".")[0];
            const label = id || de || busBase || busShort || "Player";
            const matchIdx = mediaPlayerMatchIndex(p, allowed);
            out.push({
                label: label,
                identity: id,
                desktopEntry: de,
                dbusName: bus,
                busBase: busBase,
                isPlaying: !!p.isPlaying,
                allowed: matchIdx >= 0
            });
        }
        return out;
    }

    readonly property var activePlayer: {
        const list = Mpris.players ? Mpris.players.values : [];
        const allowed = ShellConfig.mediaAllowedPlayers;
        if (!list || list.length === 0) return null;

        const isFiltered = Array.isArray(allowed) && allowed.length > 0;
        const candidates = [];

        // Read reactive properties on every player up front so QML tracks changes on all of them
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!p) continue;
            const playing = !!p.isPlaying;
            const state = p.playbackState;
            const title = p.trackTitle ? String(p.trackTitle).trim() : "";
            const art = p.trackArtUrl ? String(p.trackArtUrl).trim() : "";
            const matchIdx = mediaPlayerMatchIndex(p, allowed);
            if (matchIdx < 0) continue;
            candidates.push({
                player: p,
                matchIdx: matchIdx,
                playing: playing,
                stopped: state === MprisPlaybackState.Stopped,
                hasTitle: title !== "",
                hasArt: art !== "",
                origIdx: i
            });
        }

        if (candidates.length === 0) return null;

        let best = candidates[0];
        for (let i = 1; i < candidates.length; i++) {
            const c = candidates[i];
            if (c.playing !== best.playing) {
                if (c.playing) best = c;
                continue;
            }
            if (isFiltered && c.matchIdx !== best.matchIdx) {
                if (c.matchIdx < best.matchIdx) best = c;
                continue;
            }
            if (!isFiltered) {
                const cRich = c.hasTitle && c.hasArt;
                const bRich = best.hasTitle && best.hasArt;
                if (cRich !== bRich) {
                    if (cRich) best = c;
                    continue;
                }
                if (c.hasTitle !== best.hasTitle) {
                    if (c.hasTitle) best = c;
                    continue;
                }
            }
            if (c.stopped !== best.stopped) {
                if (!c.stopped) best = c;
                continue;
            }
            if (c.origIdx < best.origIdx) best = c;
        }
        return best.player;
    }

    readonly property bool hasActiveMedia: activePlayer !== null
    readonly property bool mediaPlaying: activePlayer ? !!activePlayer.isPlaying : false
    readonly property int mediaPlaybackState: activePlayer ? activePlayer.playbackState : MprisPlaybackState.Stopped
    readonly property string mediaTitle: (activePlayer && activePlayer.trackTitle) ? activePlayer.trackTitle : "Nothing Playing"
    readonly property string mediaArtist: (activePlayer && activePlayer.trackArtist) ? activePlayer.trackArtist : (activePlayer ? (activePlayer.identity || "") : "")
    readonly property string mediaAlbum: (activePlayer && activePlayer.trackAlbum) ? activePlayer.trackAlbum : ""
    readonly property string mediaIdentity: (activePlayer && activePlayer.identity) ? activePlayer.identity : ""

    // Stabilize album art across transient empty-artUrl metadata updates on the same track,
    // and mirror http(s):// artwork into ~/.cache/material-glass/art/<sha256[:16]>.img via curl
    // so Qt Image loads local file:// paths and never hangs on stalled QNetworkAccessManager HTTP/2 sockets.
    readonly property string rawMediaArtUrl: (activePlayer && activePlayer.trackArtUrl) ? String(activePlayer.trackArtUrl).trim() : ""
    readonly property string mediaTrackKey: activePlayer
        ? ((activePlayer.dbusName || activePlayer.identity || "") + "||" + (activePlayer.trackTitle || "") + "||" + (activePlayer.trackArtist || ""))
        : ""
    property string _stableArtTrackKey: ""
    property string _stableArtUrl: ""

    readonly property string stableRawMediaArtUrl: rawMediaArtUrl !== ""
        ? rawMediaArtUrl
        : (mediaTrackKey !== "" && mediaTrackKey === _stableArtTrackKey ? _stableArtUrl : "")

    property string _cachedArtSourceUrl: ""
    property string _cachedArtLocalUrl: ""
    property string _pendingArtFetchUrl: ""
    property string _queuedArtFetchUrl: ""
    property string _fetchedArtStdout: ""
    property int _artFetchRetry: 0

    function _syncStableMediaArt() {
        const raw = root.rawMediaArtUrl;
        const key = root.mediaTrackKey;
        if (!root.activePlayer || key === "") {
            _stableArtTrackKey = "";
            _stableArtUrl = "";
            return;
        }
        if (raw !== "") {
            _stableArtTrackKey = key;
            _stableArtUrl = raw;
        } else if (key !== _stableArtTrackKey) {
            _stableArtTrackKey = key;
            _stableArtUrl = "";
        }
    }

    function _startArtFetch(url) {
        if (!url) return;
        if (artFetchProc.running) {
            if (_pendingArtFetchUrl === url) return;
            _queuedArtFetchUrl = url;
            artFetchProc.running = false;
            return;
        }
        _pendingArtFetchUrl = url;
        _queuedArtFetchUrl = "";
        _fetchedArtStdout = "";
        artFetchProc.command = ["sh", "-c",
            "url=\"$1\"\n" +
            "dir=\"$HOME/.cache/material-glass/art\"\n" +
            "mkdir -p \"$dir\" || exit 1\n" +
            "hash=$(printf '%s' \"$url\" | sha256sum | cut -c1-16)\n" +
            "out=\"$dir/$hash.img\"\n" +
            "if [ -s \"$out\" ]; then\n" +
            "  touch \"$out\" 2>/dev/null || true\n" +
            "  printf 'file://%s\\n' \"$out\"\n" +
            "  exit 0\n" +
            "fi\n" +
            "tmp=\"$out.tmp.$$\"\n" +
            "if curl -fsSL --connect-timeout 4 --max-time 8 --retry 1 -A 'material-glass/1.0' \"$url\" -o \"$tmp\" && [ -s \"$tmp\" ]; then\n" +
            "  mv -f \"$tmp\" \"$out\"\n" +
            "  ls -1t \"$dir\"/*.img 2>/dev/null | tail -n +33 | xargs -r rm -f 2>/dev/null || true\n" +
            "  printf 'file://%s\\n' \"$out\"\n" +
            "  exit 0\n" +
            "fi\n" +
            "rm -f \"$tmp\"\n" +
            "exit 1",
            "--", url];
        artFetchProc.running = true;
    }

    function _syncLocalMediaArt() {
        const raw = root.stableRawMediaArtUrl;
        if (raw === "") {
            artRetryTimer.stop();
            _artFetchRetry = 0;
            _queuedArtFetchUrl = "";
            _cachedArtSourceUrl = "";
            _cachedArtLocalUrl = "";
            return;
        }
        if (!/^https?:\/\//i.test(raw)) {
            artRetryTimer.stop();
            _artFetchRetry = 0;
            _queuedArtFetchUrl = "";
            _cachedArtSourceUrl = raw;
            _cachedArtLocalUrl = raw;
            return;
        }
        if (_cachedArtSourceUrl === raw && _cachedArtLocalUrl !== "") return;
        artRetryTimer.stop();
        _artFetchRetry = 0;
        _startArtFetch(raw);
    }

    Process {
        id: artFetchProc
        stdout: SplitParser {
            onRead: line => {
                const trimmed = line.trim();
                if (trimmed !== "") root._fetchedArtStdout = trimmed;
            }
        }
        onExited: (exitCode, exitStatus) => {
            const finishedUrl = root._pendingArtFetchUrl;
            const localUrl = root._fetchedArtStdout;
            const queued = root._queuedArtFetchUrl;
            root._pendingArtFetchUrl = "";
            root._queuedArtFetchUrl = "";
            root._fetchedArtStdout = "";

            if (queued !== "") {
                root._startArtFetch(queued);
                return;
            }
            if (exitCode === 0 && localUrl !== "" && finishedUrl === root.stableRawMediaArtUrl) {
                root._cachedArtSourceUrl = finishedUrl;
                root._cachedArtLocalUrl = localUrl;
                root._artFetchRetry = 0;
            } else if (finishedUrl === root.stableRawMediaArtUrl && root._artFetchRetry < 3) {
                root._artFetchRetry += 1;
                artRetryTimer.interval = 800 * Math.pow(2, root._artFetchRetry - 1);
                artRetryTimer.restart();
            }
        }
    }

    Timer {
        id: artRetryTimer
        repeat: false
        onTriggered: {
            const raw = root.stableRawMediaArtUrl;
            if (raw !== "" && /^https?:\/\//i.test(raw) && root._cachedArtSourceUrl !== raw) {
                root._startArtFetch(raw);
            }
        }
    }

    onRawMediaArtUrlChanged: _syncStableMediaArt()
    onMediaTrackKeyChanged: _syncStableMediaArt()
    onActivePlayerChanged: _syncStableMediaArt()
    onStableRawMediaArtUrlChanged: _syncLocalMediaArt()

    readonly property string mediaArtUrl: {
        const raw = stableRawMediaArtUrl;
        if (raw === "") return "";
        if (!/^https?:\/\//i.test(raw)) return raw;
        return (_cachedArtSourceUrl === raw) ? _cachedArtLocalUrl : "";
    }
    readonly property real mediaLength: (activePlayer && activePlayer.lengthSupported && activePlayer.length > 0) ? activePlayer.length : 0
    readonly property bool mediaCanSeek: activePlayer ? (!!activePlayer.canSeek && !!activePlayer.positionSupported && mediaLength > 0) : false
    readonly property bool mediaCanRaise: activePlayer ? !!activePlayer.canRaise : false

    // Real-time Audio Spectrum Visualizer (cava via PipeWire/PulseAudio monitor)
    readonly property int audioSpectrumBars: 10
    property var audioSpectrum: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property bool audioSpectrumActive: false
    property bool cavaAvailable: true

    function _resetAudioSpectrum() {
        const zeros = new Array(root.audioSpectrumBars);
        for (let i = 0; i < root.audioSpectrumBars; i++) zeros[i] = 0;
        root.audioSpectrum = zeros;
        root.audioSpectrumActive = false;
    }

    Process {
        id: cavaProc
        command: ["sh", "-c",
            "command -v cava >/dev/null 2>&1 || exit 127\n" +
            "exec cava -p /dev/fd/3 3<<'EOF'\n" +
            "[general]\n" +
            "framerate = 45\n" +
            "bars = 10\n" +
            "autosens = 1\n" +
            "sensitivity = 70\n" +
            "lower_cutoff_freq = 50\n" +
            "higher_cutoff_freq = 12000\n" +
            "sleep_timer = 3\n" +
            "[input]\n" +
            "method = pulse\n" +
            "source = auto\n" +
            "[output]\n" +
            "method = raw\n" +
            "raw_target = /dev/stdout\n" +
            "data_format = ascii\n" +
            "ascii_max_range = 100\n" +
            "bar_delimiter = 59\n" +
            "[smoothing]\n" +
            "monstercat = 0\n" +
            "waves = 0\n" +
            "noise_reduction = 75\n" +
            "EOF"
        ]
        running: ShellState.widgetsVisible && root.cavaAvailable
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(";");
                if (parts.length < root.audioSpectrumBars) return;
                const next = new Array(root.audioSpectrumBars);
                let anyActive = false;
                for (let i = 0; i < root.audioSpectrumBars; i++) {
                    const v = parseInt(parts[i], 10);
                    const norm = isNaN(v) ? 0 : Math.max(0, Math.min(1, v / 100.0));
                    next[i] = norm;
                    if (norm > 0.01) anyActive = true;
                }
                if (!anyActive && !root.audioSpectrumActive) return;
                root.audioSpectrum = next;
                root.audioSpectrumActive = anyActive;
            }
        }
        onRunningChanged: {
            if (!running) root._resetAudioSpectrum();
        }
        onExited: (exitCode, exitStatus) => {
            root._resetAudioSpectrum();
            if (exitCode === 127) {
                root.cavaAvailable = false;
                return;
            }
            if (ShellState.widgetsVisible && root.cavaAvailable) {
                cavaRestartTimer.restart();
            }
        }
    }

    Timer {
        id: cavaRestartTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (ShellState.widgetsVisible && root.cavaAvailable && !cavaProc.running) {
                cavaProc.running = true;
            }
        }
    }

    // Telemetry (CPU, RAM, Disk, Temp, Uptime, Host/OS)
    property real cpuUsage: 0.0
    property real ramUsage: 0.0
    property string ramDetail: "0 / 0 GB"
    property real diskUsage: 0.0
    property string diskDetail: "0 / 0 GB"
    property int cpuTemp: 0
    property string uptimeText: "0m"
    property string userName: Quickshell.env("USER") || "lordofthesticks"
    property string realName: ""
    property string avatarPath: ""
    property string hostName: "fedora"
    property string kernelVersion: ""

    property real _prevCpuTotal: 0
    property real _prevCpuIdle: 0

    // Persistent telemetry worker (eliminates 1,200 python3 forks/hour)
    Process {
        id: telemetryProc
        command: ["python3", "-u", "-c",
            "import json, os, pwd, re, shutil, socket, subprocess, platform, glob, time\n" +
            "host = socket.gethostname()\n" +
            "kern = platform.release()\n" +
            "uid = os.getuid()\n" +
            "pw = pwd.getpwuid(uid)\n" +
            "uname = pw.pw_name\n" +
            "rname = pw.pw_gecos.split(',')[0].strip() if pw.pw_gecos else ''\n" +
            "avatar = ''\n" +
            "try:\n" +
            "  out = subprocess.check_output(['busctl', 'get-property', 'org.freedesktop.Accounts', f'/org/freedesktop/Accounts/User{uid}', 'org.freedesktop.Accounts.User', 'IconFile', 'RealName'], text=True, stderr=subprocess.DEVNULL, timeout=2)\n" +
            "  vals = re.findall(r'^s\\s+\"(.*)\"$', out, re.M)\n" +
            "  if len(vals) >= 1 and vals[0] and os.path.isfile(vals[0]) and os.access(vals[0], os.R_OK): avatar = vals[0]\n" +
            "  if len(vals) >= 2 and vals[1]: rname = vals[1]\n" +
            "except Exception: pass\n" +
            "if not avatar:\n" +
            "  for cand in (f'/var/lib/AccountsService/icons/{uname}', os.path.expanduser('~/.face'), os.path.expanduser('~/.face.icon')):\n" +
            "    if os.path.isfile(cand) and os.access(cand, os.R_OK): avatar = cand; break\n" +
            "tz_paths = sorted(glob.glob('/sys/class/thermal/thermal_zone*/temp'))\n" +
            "tick = 0\n" +
            "du_u, du_d = 0.0, '0 / 0 GB'\n" +
            "while True:\n" +
            "  try:\n" +
            "    with open('/proc/stat') as f:\n" +
            "      c = list(map(int, f.readline().split()[1:]))\n" +
            "    cpu_total = sum(c); cpu_idle = c[3] + (c[4] if len(c)>4 else 0)\n" +
            "    mt, ma = 1, 0\n" +
            "    with open('/proc/meminfo') as f:\n" +
            "      for l in f:\n" +
            "        if l.startswith('MemTotal:'): mt = int(l.split()[1])\n" +
            "        elif l.startswith('MemAvailable:'): ma = int(l.split()[1]); break\n" +
            "    mu = max(0, mt - ma)\n" +
            "    if tick % 20 == 0:\n" +
            "      du = shutil.disk_usage('/')\n" +
            "      du_u = du.used / du.total\n" +
            "      du_d = f'{du.used/1e9:.0f} / {du.total/1e9:.0f} GB'\n" +
            "    temp = 0\n" +
            "    for p in tz_paths:\n" +
            "      try:\n" +
            "        with open(p) as f: v = int(f.read().strip()) // 1000\n" +
            "        if 20 <= v <= 110: temp = max(temp, v)\n" +
            "      except Exception: pass\n" +
            "    with open('/proc/uptime') as f:\n" +
            "      up = int(float(f.read().split()[0]))\n" +
            "    h, m = divmod(up // 60, 60)\n" +
            "    up_s = f'{h}h {m}m' if h > 0 else f'{m}m'\n" +
            "    payload = {'ct':cpu_total,'ci':cpu_idle,'ru':mu/mt,'rd':f'{mu/1048576:.1f} / {mt/1048576:.0f} GB','du':du_u,'dd':du_d,'temp':temp,'up':up_s}\n" +
            "    if tick == 0:\n" +
            "      payload['host'] = host; payload['kern'] = kern; payload['user'] = uname; payload['realName'] = rname; payload['avatar'] = avatar\n" +
            "    print(json.dumps(payload), flush=True)\n" +
            "  except Exception: pass\n" +
            "  tick += 1\n" +
            "  time.sleep(3.0)\n"
        ]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line.trim());
                    if (root._prevCpuTotal > 0) {
                        const dt = d.ct - root._prevCpuTotal;
                        const di = d.ci - root._prevCpuIdle;
                        if (dt > 0) root.cpuUsage = Math.max(0, Math.min(1, (dt - di) / dt));
                    }
                    root._prevCpuTotal = d.ct;
                    root._prevCpuIdle = d.ci;
                    root.ramUsage = d.ru || 0;
                    root.ramDetail = d.rd || "";
                    root.diskUsage = d.du || 0;
                    root.diskDetail = d.dd || "";
                    root.cpuTemp = d.temp || 0;
                    root.uptimeText = d.up || "0m";
                    if (d.host) root.hostName = d.host;
                    if (d.kern) root.kernelVersion = d.kern;
                    if (d.user) root.userName = d.user;
                    if (typeof d.realName === "string" && d.realName.length > 0) root.realName = d.realName;
                    if (typeof d.avatar === "string" && d.avatar.length > 0) root.avatarPath = d.avatar;
                } catch (e) {}
            }
        }
        onExited: telemetryRestartTimer.restart()
    }

    Timer {
        id: telemetryRestartTimer
        interval: 5000
        repeat: false
        onTriggered: {
            if (!telemetryProc.running) telemetryProc.running = true;
        }
    }

    // Event-driven Network SSID & signal monitor (`nmcli monitor` + 60s signal refresh + `--rescan no`)
    Process {
        id: netProc
        stdinEnabled: true
        command: ["python3", "-u", "-c",
            "import subprocess, json, select, sys, time\n" +
            "def query():\n" +
            "  ssid, sig, eth = '', 0, False\n" +
            "  try:\n" +
            "    d_out = subprocess.check_output(['nmcli', '-t', '-f', 'TYPE,STATE', 'dev'], text=True, timeout=3)\n" +
            "    wifi_conn = False\n" +
            "    for line in d_out.splitlines():\n" +
            "      if line.startswith('ethernet:connected'): eth = True\n" +
            "      elif line.startswith('wifi:connected'): wifi_conn = True\n" +
            "    if wifi_conn:\n" +
            "      out = subprocess.check_output(['nmcli', '-t', '-f', 'ACTIVE,SSID,SIGNAL', 'dev', 'wifi', 'list', '--rescan', 'no'], text=True, timeout=3)\n" +
            "      for line in out.splitlines():\n" +
            "        if line.startswith('yes:'):\n" +
            "          parts = line.rsplit(':', 1)\n" +
            "          sig = int(parts[1]) if len(parts) == 2 and parts[1].isdigit() else 0\n" +
            "          ssid = parts[0][4:].replace('\\\\:', ':') if len(parts) >= 1 else ''\n" +
            "          break\n" +
            "  except Exception: pass\n" +
            "  print(json.dumps({'ssid':ssid,'sig':sig,'eth':eth}), flush=True)\n" +
            "query()\n" +
            "mon = None\n" +
            "try:\n" +
            "  mon = subprocess.Popen(['nmcli', 'monitor'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)\n" +
            "except Exception: pass\n" +
            "fds = [sys.stdin] + ([mon.stdout] if mon and mon.stdout else [])\n" +
            "while True:\n" +
            "  r, _, _ = select.select(fds, [], [], 60.0)\n" +
            "  if r:\n" +
            "    for fd in r:\n" +
            "      line = fd.readline()\n" +
            "      if line == '':\n" +
            "        if fd is sys.stdin: sys.exit(0)\n" +
            "        fds = [sys.stdin]\n" +
            "    # Drain bursty nmcli monitor lines before querying once\n" +
            "    time.sleep(0.35)\n" +
            "    while True:\n" +
            "      r2, _, _ = select.select(fds, [], [], 0.0)\n" +
            "      if not r2: break\n" +
            "      for fd in r2:\n" +
            "        if fd.readline() == '' and fd is sys.stdin: sys.exit(0)\n" +
            "  query()\n"
        ]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line.trim());
                    root.wifiSsid = d.ssid || "";
                    root.wifiSignal = d.sig || 0;
                    root.ethernetConnected = !!d.eth;
                } catch (e) {}
            }
        }
        onExited: netRestartTimer.restart()
    }

    Timer {
        id: netRestartTimer
        interval: 5000
        repeat: false
        onTriggered: {
            if (!netProc.running) netProc.running = true;
        }
    }

    Connections {
        target: ShellState
        function onActivePopoverChanged() {
            if (ShellState.activePopover === "control") root.refreshNetwork();
        }
    }

    // Weather Widget Data (wttr.in JSON via native QML XMLHttpRequest — zero python3 forks)
    property bool weatherLoaded: false
    property bool weatherLoading: false
    property string weatherTemp: "--"
    property string weatherFeels: "--"
    property string weatherDesc: "Loading sky..."
    property string weatherCity: "Local"
    property string weatherRegion: ""
    property string weatherHumidity: "--"
    property string weatherWind: "--"
    property string weatherUv: "--"
    property string weatherVisibility: "--"
    property string weatherPressure: "--"
    property string weatherHigh: "--"
    property string weatherLow: "--"
    property string weatherSunrise: "--"
    property string weatherSunset: "--"
    property string weatherUpdated: ""
    property var weatherForecast: []
    property string weatherIcon: "partly_cloudy_day"
    property var _weatherXhr: null

    function _formatIsoWeekday(isoDate) {
        if (!isoDate || typeof isoDate !== "string") return "";
        const parts = isoDate.split("-");
        if (parts.length !== 3) return isoDate;
        const dt = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10));
        return isNaN(dt.getTime()) ? isoDate : Qt.formatDate(dt, "ddd");
    }

    function refreshWeather() {
        if (weatherLoading) return;
        weatherLoading = true;
        const xhr = new XMLHttpRequest();
        _weatherXhr = xhr;
        weatherTimeoutTimer.restart();
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (_weatherXhr !== xhr) return;
            _weatherXhr = null;
            weatherTimeoutTimer.stop();
            weatherLoading = false;
            try {
                if (xhr.status >= 200 && xhr.status < 300 && xhr.responseText) {
                    const data = JSON.parse(xhr.responseText);
                    const cur = (data.current_condition && data.current_condition[0]) ? data.current_condition[0] : null;
                    if (!cur) throw new Error("missing current_condition");
                    const area = (data.nearest_area && data.nearest_area[0]) ? data.nearest_area[0] : {};
                    const city = (area.areaName && area.areaName[0] && area.areaName[0].value) ? area.areaName[0].value : "Local";
                    const region = (area.region && area.region[0] && area.region[0].value)
                        ? area.region[0].value
                        : ((area.country && area.country[0] && area.country[0].value) ? area.country[0].value : "");
                    const days = Array.isArray(data.weather) ? data.weather : [];
                    const d0 = days.length > 0 ? days[0] : {};
                    const astro = (d0.astronomy && d0.astronomy[0]) ? d0.astronomy[0] : {};
                    const windSpd = cur.windspeedKmph !== undefined ? String(cur.windspeedKmph) : "--";
                    const windDir = cur.winddir16Point || "";

                    root.weatherLoaded = true;
                    root.weatherTemp = (cur.temp_C !== undefined ? cur.temp_C : "--") + "°";
                    root.weatherFeels = (cur.FeelsLikeC !== undefined ? cur.FeelsLikeC : "--") + "°";
                    root.weatherDesc = (cur.weatherDesc && cur.weatherDesc[0] && cur.weatherDesc[0].value) ? cur.weatherDesc[0].value : "Clear";
                    root.weatherHumidity = (cur.humidity !== undefined ? cur.humidity : "--") + "%";
                    root.weatherCity = city;
                    root.weatherRegion = region;
                    root.weatherWind = windSpd + " km/h" + (windDir ? (" " + windDir) : "");
                    root.weatherUv = cur.uvIndex !== undefined ? String(cur.uvIndex) : "--";
                    root.weatherVisibility = (cur.visibility !== undefined ? cur.visibility : "--") + " km";
                    root.weatherPressure = (cur.pressure !== undefined ? cur.pressure : "--") + " hPa";
                    root.weatherHigh = (d0.maxtempC !== undefined && d0.maxtempC !== "--") ? (d0.maxtempC + "°") : "--";
                    root.weatherLow = (d0.mintempC !== undefined && d0.mintempC !== "--") ? (d0.mintempC + "°") : "--";
                    root.weatherSunrise = astro.sunrise || "--";
                    root.weatherSunset = astro.sunset || "--";
                    root.weatherIcon = root.mapWeatherCode(cur.weatherCode || "116");
                    root.weatherUpdated = Qt.formatTime(root.now, "HH:mm");

                    const fc = [];
                    const count = Math.min(3, days.length);
                    for (let i = 0; i < count; i++) {
                        const d = days[i] || {};
                        const hrs = Array.isArray(d.hourly) ? d.hourly : [];
                        const mid = hrs.length > 0 ? hrs[Math.min(4, hrs.length - 1)] : {};
                        const lbl = (i === 0) ? "Today" : ((i === 1) ? "Tomorrow" : root._formatIsoWeekday(d.date));
                        fc.push({
                            label: lbl,
                            high: (d.maxtempC !== undefined && d.maxtempC !== "--") ? (d.maxtempC + "°") : "--",
                            low: (d.mintempC !== undefined && d.mintempC !== "--") ? (d.mintempC + "°") : "--",
                            icon: root.mapWeatherCode(mid.weatherCode || cur.weatherCode || "116"),
                            desc: (mid.weatherDesc && mid.weatherDesc[0] && mid.weatherDesc[0].value) ? mid.weatherDesc[0].value : ""
                        });
                    }
                    root.weatherForecast = fc;
                } else if (!root.weatherLoaded) {
                    root.weatherDesc = "Offline";
                }
            } catch (e) {
                if (!root.weatherLoaded) root.weatherDesc = "Offline";
            }
        };
        xhr.open("GET", "https://wttr.in/?format=j1");
        xhr.setRequestHeader("User-Agent", "curl/8.0");
        xhr.send();
    }

    function mapWeatherCode(code) {
        const c = parseInt(code);
        if (c === 113) return "clear_day";
        if (c === 116) return "partly_cloudy_day";
        if (c === 119 || c === 122) return "cloud";
        if (c === 143 || c === 248 || c === 260) return "foggy";
        if ([176, 263, 266, 293, 296, 299, 302, 305, 308, 353, 356, 359].indexOf(c) !== -1) return "rainy";
        if ([200, 386, 389, 392, 395].indexOf(c) !== -1) return "thunderstorm";
        if ([179, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371].indexOf(c) !== -1) return "weather_snowy";
        return "partly_cloudy_day";
    }

    Timer {
        id: weatherTimeoutTimer
        interval: 7000
        repeat: false
        onTriggered: {
            if (root._weatherXhr) {
                try { root._weatherXhr.abort(); } catch (e) {}
                root._weatherXhr = null;
            }
            root.weatherLoading = false;
            if (!root.weatherLoaded) root.weatherDesc = "Offline";
        }
    }

    Timer {
        interval: 1200000 // 20 mins
        running: true
        repeat: true
        onTriggered: root.refreshWeather()
    }

    Component.onCompleted: {
        root.refreshWeather();
        root._syncStableMediaArt();
        root._syncLocalMediaArt();
    }

    // Antigravity Gemini Quota Data (`agy usage --json`)
    property bool agyQuotaLoaded: false
    readonly property bool agyQuotaLoading: agyQuotaProc.running
    property string agyQuotaError: ""
    property string agyQuotaUpdated: ""
    property real geminiWeeklyFraction: 0.0
    property int geminiWeeklyPercent: 0
    property real geminiWeeklyResetMs: 0
    readonly property real geminiWeeklyPace: {
        if (!geminiWeeklyResetMs || geminiWeeklyResetMs <= 0) return -1;
        const diffMs = geminiWeeklyResetMs - root.nowMinuteMs;
        return Math.max(0, Math.min(1, diffMs / 604800000.0));
    }
    property real gemini5hFraction: 0.0
    property int gemini5hPercent: 0
    property real gemini5hResetMs: 0

    function refreshAgyQuota() {
        if (agyQuotaProc.running) return;
        agyQuotaProc.running = true;
        agyQuotaTimer.restart();
    }

    function formatQuotaReset(resetMs, fraction) {
        if (!resetMs || resetMs <= 0) {
            return fraction >= 0.995 ? "Full" : "—";
        }
        const diffSec = Math.floor((resetMs - root.nowMinuteMs) / 1000);
        if (diffSec <= 0) return "Now";
        const days = Math.floor(diffSec / 86400);
        const hours = Math.floor((diffSec % 86400) / 3600);
        const mins = Math.floor((diffSec % 3600) / 60);
        if (days > 0) return days + "d " + hours + "h";
        if (hours > 0) return hours + "h " + mins + "m";
        if (mins > 0) return mins + "m";
        return "<1m";
    }

    Process {
        id: agyQuotaProc
        command: ["sh", "-c", "agy_bin=$(command -v agy 2>/dev/null || printf '%s/.local/bin/agy' \"$HOME\"); [ -x \"$agy_bin\" ] && exec \"$agy_bin\" usage --json 2>/dev/null"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    root.agyQuotaError = "Unavailable";
                    return;
                }
                try {
                    const d = JSON.parse(raw);
                    const groupsRaw = (d && d.status === "SUCCESS" && d.command && d.command.data && Array.isArray(d.command.data.groups))
                        ? d.command.data.groups
                        : null;
                    if (!groupsRaw) {
                        root.agyQuotaError = (d && d.status && d.status !== "SUCCESS") ? String(d.status) : "Unavailable";
                        return;
                    }
                    let geminiGroup = null;
                    for (let i = 0; i < groupsRaw.length; i++) {
                        if (/gemini/i.test(groupsRaw[i].name || "")) {
                            geminiGroup = groupsRaw[i];
                            break;
                        }
                    }
                    const buckets = (geminiGroup && Array.isArray(geminiGroup.buckets)) ? geminiGroup.buckets : [];
                    let weekly = null;
                    let fiveH = null;
                    for (let i = 0; i < buckets.length; i++) {
                        const b = buckets[i];
                        const win = (b.window || "").toLowerCase();
                        const bid = (b.id || "").toLowerCase();
                        if (win === "weekly" || bid === "gemini-weekly") weekly = b;
                        else if (win === "5h" || bid === "gemini-5h") fiveH = b;
                    }
                    if (!weekly && !fiveH) {
                        root.agyQuotaError = "No Gemini data";
                        return;
                    }
                    if (weekly) {
                        const wf = (typeof weekly.remaining_fraction === "number")
                            ? Math.max(0, Math.min(1, weekly.remaining_fraction))
                            : 0;
                        const wMs = (typeof weekly.reset_time === "string" && weekly.reset_time !== "")
                            ? Date.parse(weekly.reset_time)
                            : 0;
                        root.geminiWeeklyFraction = wf;
                        root.geminiWeeklyPercent = Math.round(wf * 100);
                        root.geminiWeeklyResetMs = isNaN(wMs) ? 0 : wMs;
                    }
                    if (fiveH) {
                        const ff = (typeof fiveH.remaining_fraction === "number")
                            ? Math.max(0, Math.min(1, fiveH.remaining_fraction))
                            : 0;
                        const fMs = (typeof fiveH.reset_time === "string" && fiveH.reset_time !== "")
                            ? Date.parse(fiveH.reset_time)
                            : 0;
                        root.gemini5hFraction = ff;
                        root.gemini5hPercent = Math.round(ff * 100);
                        root.gemini5hResetMs = isNaN(fMs) ? 0 : fMs;
                    }
                    root.agyQuotaLoaded = true;
                    root.agyQuotaError = "";
                    root.agyQuotaUpdated = Qt.formatTime(root.now, "HH:mm");
                } catch (e) {
                    root.agyQuotaError = "Parse error";
                }
            }
        }
    }

    Timer {
        id: agyQuotaTimer
        interval: 300000 // 5 mins
        running: true
        repeat: true
        onTriggered: {
            if (!agyQuotaProc.running) agyQuotaProc.running = true;
        }
    }

    // Greeting helper
    function greeting() {
        const h = now.getHours();
        if (h < 5) return "Late night focus";
        if (h < 12) return "Good morning";
        if (h < 17) return "Good afternoon";
        if (h < 21) return "Good evening";
        return "Good night";
    }
}
