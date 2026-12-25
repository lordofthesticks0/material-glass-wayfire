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

    // Live system clock
    SystemClock {
        id: sysClock
        precision: SystemClock.Seconds
    }
    readonly property date now: sysClock.date

    // PipeWire Audio
    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    PwNodePeakMonitor {
        id: peakMonitor
        node: Pipewire.defaultAudioSink
        enabled: root.hasActiveMedia && root.mediaPlaying
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: (sink && sink.audio && typeof sink.audio.volume === "number")
        ? Math.max(0, Math.min(1.25, sink.audio.volume))
        : 0.5
    readonly property bool muted: (sink && sink.audio) ? !!sink.audio.muted : false
    readonly property real audioPeak: peakMonitor.peak || 0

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

    function volumeIcon() {
        if (muted || volume <= 0.005) return "volume_off";
        if (volume < 0.35) return "volume_down";
        return "volume_up";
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
        netPollTimer.restart();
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

    // Active MPRIS Player
    readonly property var activePlayer: {
        const list = Mpris.players ? Mpris.players.values : [];
        if (!list || list.length === 0) return null;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].isPlaying) return list[i];
        }
        return list[0];
    }
    readonly property bool hasActiveMedia: activePlayer !== null
    readonly property bool mediaPlaying: activePlayer ? !!activePlayer.isPlaying : false
    readonly property string mediaTitle: (activePlayer && activePlayer.trackTitle) ? activePlayer.trackTitle : "Nothing Playing"
    readonly property string mediaArtist: (activePlayer && activePlayer.trackArtist) ? activePlayer.trackArtist : (activePlayer ? (activePlayer.identity || "") : "")
    readonly property string mediaArtUrl: (activePlayer && activePlayer.trackArtUrl) ? activePlayer.trackArtUrl : ""

    // Telemetry (CPU, RAM, Disk, Temp, Uptime, Host/OS)
    property real cpuUsage: 0.0
    property real ramUsage: 0.0
    property string ramDetail: "0 / 0 GB"
    property real diskUsage: 0.0
    property string diskDetail: "0 / 0 GB"
    property int cpuTemp: 0
    property string uptimeText: "0m"
    property string userName: Quickshell.env("USER") || "lordofthesticks"
    property string hostName: "fedora"
    property string kernelVersion: ""

    property real _prevCpuTotal: 0
    property real _prevCpuIdle: 0

    Process {
        id: telemetryProc
        command: ["python3", "-c",
            "import json, os, shutil, socket, platform, glob\n" +
            "# CPU raw counters\n" +
            "c = list(map(int, open('/proc/stat').readline().split()[1:]))\n" +
            "cpu_total = sum(c); cpu_idle = c[3] + (c[4] if len(c)>4 else 0)\n" +
            "# RAM\n" +
            "mi = {}\n" +
            "for l in open('/proc/meminfo'):\n" +
            "  k, v = l.split(':', 1); mi[k] = int(v.strip().split()[0])\n" +
            "mt = mi.get('MemTotal', 1); ma = mi.get('MemAvailable', 0)\n" +
            "mu = mt - ma\n" +
            "# Disk\n" +
            "du = shutil.disk_usage('/')\n" +
            "# Temp\n" +
            "temp = 0\n" +
            "for p in sorted(glob.glob('/sys/class/thermal/thermal_zone*/temp')):\n" +
            "  try:\n" +
            "    v = int(open(p).read().strip()) // 1000\n" +
            "    if 20 <= v <= 110: temp = max(temp, v)\n" +
            "  except: pass\n" +
            "# Uptime\n" +
            "up = int(float(open('/proc/uptime').read().split()[0]))\n" +
            "h, m = divmod(up // 60, 60)\n" +
            "up_s = f'{h}h {m}m' if h > 0 else f'{m}m'\n" +
            "print(json.dumps({'ct':cpu_total,'ci':cpu_idle,'ru':mu/mt,'rd':f'{mu/1048576:.1f} / {mt/1048576:.0f} GB','du':du.used/du.total,'dd':f'{du.used/1e9:.0f} / {du.total/1e9:.0f} GB','temp':temp,'up':up_s,'host':socket.gethostname(),'kern':platform.release()}))"
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim());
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
                    root.hostName = d.host || "fedora";
                    root.kernelVersion = d.kern || "";
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: telemetryProc.running = true
    }

    // Network SSID & signal poll
    Process {
        id: netProc
        command: ["python3", "-c",
            "import subprocess, json\n" +
            "ssid, sig, eth = '', 0, False\n" +
            "try:\n" +
            "  out = subprocess.check_output(['nmcli', '-t', '-f', 'ACTIVE,SSID,SIGNAL', 'dev', 'wifi'], text=True, timeout=3)\n" +
            "  for line in out.splitlines():\n" +
            "    if line.startswith('yes:'):\n" +
            "      parts = line.split(':')\n" +
            "      ssid = parts[1] if len(parts)>1 else ''\n" +
            "      sig = int(parts[2]) if len(parts)>2 and parts[2].isdigit() else 0\n" +
            "      break\n" +
            "  d_out = subprocess.check_output(['nmcli', '-t', '-f', 'TYPE,STATE', 'dev'], text=True, timeout=3)\n" +
            "  for line in d_out.splitlines():\n" +
            "    if line.startswith('ethernet:connected'): eth = True\n" +
            "except Exception: pass\n" +
            "print(json.dumps({'ssid':ssid,'sig':sig,'eth':eth}))"
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim());
                    root.wifiSsid = d.ssid || "";
                    root.wifiSignal = d.sig || 0;
                    root.ethernetConnected = !!d.eth;
                } catch (e) {}
            }
        }
    }

    Timer {
        id: netPollTimer
        interval: 8000
        running: true
        repeat: true
        onTriggered: netProc.running = true
    }

    // Weather Widget Data (wttr.in JSON, graceful offline fallback)
    property bool weatherLoaded: false
    property string weatherTemp: "--"
    property string weatherFeels: "--"
    property string weatherDesc: "Loading sky..."
    property string weatherCity: "Local"
    property string weatherHumidity: "--"
    property string weatherIcon: "partly_cloudy_day"

    function refreshWeather() {
        weatherProc.running = true;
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

    Process {
        id: weatherProc
        command: ["python3", "-c",
            "import urllib.request, json\n" +
            "try:\n" +
            "  req = urllib.request.Request('https://wttr.in/?format=j1', headers={'User-Agent': 'curl/8.0'})\n" +
            "  data = json.loads(urllib.request.urlopen(req, timeout=6).read().decode())\n" +
            "  cur = data['current_condition'][0]\n" +
            "  area = data.get('nearest_area', [{}])[0]\n" +
            "  city = (area.get('areaName', [{}])[0].get('value') or 'Local')\n" +
            "  print(json.dumps({'ok':True,'temp':cur.get('temp_C','--'),'feels':cur.get('FeelsLikeC','--'),'desc':cur.get('weatherDesc',[{}])[0].get('value','Clear'),'hum':cur.get('humidity','--'),'code':cur.get('weatherCode','116'),'city':city}))\n" +
            "except Exception:\n" +
            "  print(json.dumps({'ok':False}))"
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim());
                    if (d.ok) {
                        root.weatherLoaded = true;
                        root.weatherTemp = d.temp + "°";
                        root.weatherFeels = d.feels + "°";
                        root.weatherDesc = d.desc;
                        root.weatherHumidity = d.hum + "%";
                        root.weatherCity = d.city;
                        root.weatherIcon = root.mapWeatherCode(d.code);
                    } else if (!root.weatherLoaded) {
                        root.weatherDesc = "Offline";
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 1200000 // 20 mins
        running: true
        repeat: true
        onTriggered: weatherProc.running = true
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
