pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Coordinates Dynamic Island compact/expanded state, shared geometry handoff,
// clash-safe peek banner priority queue, and on-demand 48-bar CAVA spectrum.
Singleton {
    id: root

    // Geometry synced from the compact bar pill so the expanded overlay morphs from/to the exact same rect
    property real compactWidth: 112
    property real compactTargetWidth: 112
    readonly property real compactHeight: 26
    readonly property real compactTopY: Math.round((Theme.barHeight - compactHeight) * 0.5)

    // Set true by DynamicIslandExpanded while it is visible / morphing open or closed
    // so DynamicIslandBar hides its pill cleanly for a seamless single-shape morph
    property bool morphActive: false

    readonly property bool isExpanded: ShellState.activePopover === "island"

    // Activity availability
    readonly property bool hasMedia: SystemService.hasActiveMedia && SystemService.mediaTitle !== "Nothing Playing"
    readonly property bool hasAgents: AntigravityService.hasActiveAgents

    // Resolved compact bar activity: preferred -> fallback -> idle
    readonly property string compactMode: {
        const pref = ShellConfig.islandCompactActivity;
        if (pref === "media") {
            if (hasMedia) return "media";
            if (hasAgents) return "antigravity";
            return "idle";
        }
        if (hasAgents) return "antigravity";
        if (hasMedia) return "media";
        return "idle";
    }

    // -------------------------------------------------------------------------
    // Peek Banner Priority Queue (clash-safe across unsynchronised sources)
    // Priorities: question (3) > done (2) > step (1) = media (1), FIFO on ties
    // -------------------------------------------------------------------------
    property var currentBanner: null
    property int bannerSeq: 0
    property string lastTransition: "clock"   // "clock_to_banner" | "banner_to_banner" | "banner_to_clock"

    property var _queue: []
    property int _nextBannerId: 1
    readonly property int _minDwellMs: 1200
    readonly property int _staleMs: 8000
    readonly property int _maxQueue: 4

    function _computeHoldMs(item) {
        if (!item) return ShellConfig.islandPeekHoldMs;
        if (item.kind === "question") return 6000;
        const base = ShellConfig.islandPeekHoldMs;
        const combinedLen = (item.title || "").length + (item.subtitle || "").length;
        if (combinedLen > 32) {
            return Math.min(7000, Math.max(base, Math.round(2400 + combinedLen * 85)));
        }
        return base;
    }

    function _pruneStale() {
        const now = Date.now();
        _queue = _queue.filter(item => item.kind === "question" || (now - item.createdAtMs) <= _staleMs);
    }

    function _popNextFromQueue() {
        _pruneStale();
        if (_queue.length === 0) return null;
        let bestIdx = 0;
        for (let i = 1; i < _queue.length; i++) {
            if (_queue[i].priority > _queue[bestIdx].priority) {
                bestIdx = i;
            }
        }
        const picked = _queue[bestIdx];
        _queue.splice(bestIdx, 1);
        return picked;
    }

    function _showBanner(item, transitionType) {
        const now = Date.now();
        item.shownAtMs = now;
        item.holdMs = _computeHoldMs(item);
        lastTransition = transitionType;
        currentBanner = item;
        bannerSeq += 1;
        preemptTimer.stop();
        bannerHoldTimer.interval = item.holdMs;
        bannerHoldTimer.restart();
    }

    function clearBanners() {
        bannerHoldTimer.stop();
        preemptTimer.stop();
        _queue = [];
        if (currentBanner !== null) {
            lastTransition = "banner_to_clock";
            currentBanner = null;
            bannerSeq += 1;
        }
    }

    function enqueueBanner(raw) {
        if (isExpanded) return;
        if (!raw || !raw.kind) return;

        // Config gates
        if (raw.kind === "media" && !ShellConfig.islandPeekMedia) return;
        if (raw.kind === "step" && !ShellConfig.islandPeekAgentSteps) return;
        if (raw.kind === "done" && !ShellConfig.islandPeekAgentDone) return;
        if (raw.kind === "question" && !ShellConfig.islandPeekAgentQuestion) return;

        const prioMap = { question: 3, done: 2, step: 1, media: 1 };
        const item = {
            id: _nextBannerId++,
            kind: raw.kind,
            priority: prioMap[raw.kind] || 1,
            title: String(raw.title || "").trim(),
            subtitle: String(raw.subtitle || "").trim(),
            artUrl: String(raw.artUrl || ""),
            convId: String(raw.convId || ""),
            toolCallId: String(raw.toolCallId || ""),
            count: raw.count || 1,
            createdAtMs: Date.now(),
            shownAtMs: 0,
            holdMs: ShellConfig.islandPeekHoldMs
        };

        if (item.title === "" && item.subtitle === "") return;

        // Duplicate question check (same toolCallId already showing or queued)
        if (item.kind === "question" && item.toolCallId !== "") {
            if (currentBanner && currentBanner.kind === "question" && currentBanner.toolCallId === item.toolCallId) {
                return;
            }
            for (let i = 0; i < _queue.length; i++) {
                if (_queue[i].kind === "question" && _queue[i].toolCallId === item.toolCallId) {
                    return;
                }
            }
        }

        // Immediate display if idle
        if (currentBanner === null) {
            _showBanner(item, "clock_to_banner");
            return;
        }

        // Coalescing in queue
        _pruneStale();
        if (item.kind === "media") {
            let replaced = false;
            for (let i = 0; i < _queue.length; i++) {
                if (_queue[i].kind === "media") {
                    _queue[i] = item;
                    replaced = true;
                    break;
                }
            }
            if (!replaced) _queue.push(item);
        } else if (item.kind === "step") {
            let merged = false;
            for (let i = 0; i < _queue.length; i++) {
                if (_queue[i].kind === "step" && _queue[i].convId === item.convId) {
                    const newCount = (_queue[i].count || 1) + 1;
                    _queue[i].count = newCount;
                    _queue[i].title = newCount + " steps done";
                    _queue[i].subtitle = item.title;
                    _queue[i].createdAtMs = item.createdAtMs;
                    merged = true;
                    break;
                }
            }
            if (!merged) _queue.push(item);
        } else if (item.kind === "done") {
            // Drop any queued step-done banners for this conversation
            _queue = _queue.filter(q => !(q.kind === "step" && q.convId === item.convId));
            _queue.push(item);
        } else {
            _queue.push(item);
        }

        // Enforce max queue length (drop lowest priority, oldest non-question)
        while (_queue.length > _maxQueue) {
            let dropIdx = -1;
            for (let i = 0; i < _queue.length; i++) {
                if (_queue[i].kind === "question") continue;
                if (dropIdx === -1 || _queue[i].priority < _queue[dropIdx].priority) {
                    dropIdx = i;
                }
            }
            if (dropIdx === -1) _queue.shift();
            else _queue.splice(dropIdx, 1);
        }

        // Check higher-priority preemption after minimum dwell
        if (item.priority > currentBanner.priority) {
            const elapsed = Date.now() - (currentBanner.shownAtMs || 0);
            if (elapsed >= _minDwellMs) {
                const next = _popNextFromQueue();
                if (next) _showBanner(next, "banner_to_banner");
            } else if (!preemptTimer.running) {
                preemptTimer.interval = Math.max(40, _minDwellMs - elapsed);
                preemptTimer.restart();
            }
        }
    }

    onIsExpandedChanged: {
        if (isExpanded) {
            clearBanners();
        }
    }

    Timer {
        id: bannerHoldTimer
        interval: 3500
        repeat: false
        onTriggered: {
            const next = root._popNextFromQueue();
            if (next) {
                root._showBanner(next, "banner_to_banner");
            } else {
                root.lastTransition = "banner_to_clock";
                root.currentBanner = null;
                root.bannerSeq += 1;
            }
        }
    }

    Timer {
        id: preemptTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (!root.currentBanner) return;
            const next = root._popNextFromQueue();
            if (next) {
                root._showBanner(next, "banner_to_banner");
            }
        }
    }

    // -------------------------------------------------------------------------
    // Media Change Detection (350ms debounce; skips Paused -> Playing resume)
    // -------------------------------------------------------------------------
    property bool _mediaInitialized: false
    property string _lastPlayerIdentity: ""
    property string _lastTrackKey: ""
    property int _lastPlaybackState: MprisPlaybackState.Stopped

    readonly property string _currentTrackKey: (SystemService.mediaTitle || "") + "||" + (SystemService.mediaArtist || "")
    readonly property string _currentPlayerKey: SystemService.activePlayer ? (SystemService.activePlayer.identity || "player") : ""

    function _evaluateMediaChange() {
        const has = root.hasMedia;
        const playing = SystemService.mediaPlaying;
        const pState = SystemService.mediaPlaybackState;
        const tKey = root._currentTrackKey;
        const pKey = root._currentPlayerKey;

        if (!_mediaInitialized) {
            _lastPlayerIdentity = pKey;
            _lastTrackKey = tKey;
            _lastPlaybackState = pState;
            _mediaInitialized = true;
            return;
        }

        if (!has) {
            _lastPlayerIdentity = "";
            _lastTrackKey = "";
            _lastPlaybackState = MprisPlaybackState.Stopped;
            return;
        }

        const trackChanged = (tKey !== _lastTrackKey) && SystemService.mediaTitle !== "" && SystemService.mediaTitle !== "Nothing Playing";
        const newPlayer = (pKey !== "" && pKey !== _lastPlayerIdentity);
        const startedFromStopped = (_lastPlaybackState === MprisPlaybackState.Stopped && pState === MprisPlaybackState.Playing);

        _lastPlayerIdentity = pKey;
        _lastTrackKey = tKey;
        _lastPlaybackState = pState;

        if (playing && (trackChanged || newPlayer || startedFromStopped)) {
            enqueueBanner({
                kind: "media",
                title: SystemService.mediaTitle,
                subtitle: SystemService.mediaArtist,
                artUrl: SystemService.mediaArtUrl
            });
        }
    }

    Timer {
        id: mediaDebounceTimer
        interval: 350
        repeat: false
        onTriggered: root._evaluateMediaChange()
    }

    Connections {
        target: SystemService
        function onMediaTitleChanged() { mediaDebounceTimer.restart(); }
        function onMediaArtistChanged() { mediaDebounceTimer.restart(); }
        function onMediaPlayingChanged() { mediaDebounceTimer.restart(); }
        function onMediaPlaybackStateChanged() { mediaDebounceTimer.restart(); }
        function onActivePlayerChanged() { mediaDebounceTimer.restart(); }
    }

    // -------------------------------------------------------------------------
    // Antigravity Transition Hooks
    // -------------------------------------------------------------------------
    Connections {
        target: AntigravityService
        function onStepCompleted(convId, stepTitle, doneCount, totalCount) {
            root.enqueueBanner({
                kind: "step",
                convId: convId,
                title: stepTitle,
                subtitle: totalCount > 0 ? (doneCount + "/" + totalCount) : ""
            });
        }
        function onAgentCompleted(convId, label, detail) {
            root.enqueueBanner({
                kind: "done",
                convId: convId,
                title: "Done",
                subtitle: detail || label
            });
        }
        function onQuestionAsked(convId, toolCallId, questionText) {
            root.enqueueBanner({
                kind: "question",
                convId: convId,
                toolCallId: toolCallId,
                title: questionText,
                subtitle: ""
            });
        }
    }

    Component.onCompleted: {
        // Hydrate baseline media state after initial MPRIS bind settles
        mediaInitTimer.restart();
    }

    Timer {
        id: mediaInitTimer
        interval: 600
        repeat: false
        onTriggered: root._evaluateMediaChange()
    }

    // -------------------------------------------------------------------------
    // On-Demand 48-Bar CAVA Spectrum (runs ONLY while expanded & media playing)
    // -------------------------------------------------------------------------
    readonly property int expandedBars: 48
    property var expandedSpectrum: {
        const a = [];
        for (let i = 0; i < 48; i++) a.push(0);
        return a;
    }
    property bool expandedSpectrumActive: false
    property bool _expandedCavaAvailable: true

    readonly property bool shouldRunExpandedCava: (isExpanded || LockState.locked) && hasMedia && SystemService.mediaPlaying && SystemService.cavaAvailable && _expandedCavaAvailable

    function _resetExpandedSpectrum() {
        const zeros = new Array(root.expandedBars);
        for (let i = 0; i < root.expandedBars; i++) zeros[i] = 0;
        root.expandedSpectrum = zeros;
        root.expandedSpectrumActive = false;
    }

    Process {
        id: expandedCavaProc
        command: ["sh", "-c",
            "command -v cava >/dev/null 2>&1 || exit 127\n" +
            "exec cava -p /dev/fd/3 3<<'EOF'\n" +
            "[general]\n" +
            "framerate = 60\n" +
            "bars = 48\n" +
            "autosens = 1\n" +
            "sensitivity = 120\n" +
            "lower_cutoff_freq = 40\n" +
            "higher_cutoff_freq = 12000\n" +
            "sleep_timer = 2\n" +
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
            "noise_reduction = 28\n" +
            "EOF"
        ]
        running: root.shouldRunExpandedCava
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(";");
                if (parts.length < root.expandedBars) return;
                const next = new Array(root.expandedBars);
                let anyActive = false;
                for (let i = 0; i < root.expandedBars; i++) {
                    const v = parseInt(parts[i], 10);
                    const norm = isNaN(v) ? 0 : Math.max(0, Math.min(1, v / 100.0));
                    next[i] = norm;
                    if (norm > 0.015) anyActive = true;
                }
                if (!anyActive && !root.expandedSpectrumActive) return;
                root.expandedSpectrum = next;
                root.expandedSpectrumActive = anyActive;
            }
        }
        onRunningChanged: {
            if (!running) root._resetExpandedSpectrum();
        }
        onExited: (exitCode, exitStatus) => {
            root._resetExpandedSpectrum();
            if (exitCode === 127) {
                root._expandedCavaAvailable = false;
            }
        }
    }
}
