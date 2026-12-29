pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Zero-polling Antigravity System State Bridge reader.
// Watches ~/.cache/antigravity-state/revision (inode preserved) and reads state.json atomically.
Singleton {
    id: root

    readonly property string stateDir: (Quickshell.env("AGY_STATE_DIR") || "") !== ""
        ? Quickshell.env("AGY_STATE_DIR")
        : ((Quickshell.env("HOME") || "/home/lordofthesticks") + "/.cache/antigravity-state")

    property var state: ({
        schemaVersion: 1,
        revision: 0,
        activeConversationId: null,
        activeConversation: null,
        summary: {
            totalConversations: 0,
            runningCount: 0,
            runningConversationIds: [],
            needsInputCount: 0,
            needsInputConversationIds: [],
            needsUserCount: 0,
            needsUserConversationIds: [],
            pausedCount: 0,
            pausedConversationIds: [],
            errorCount: 0,
            errorConversationIds: [],
            waitingOnBackgroundCount: 0,
            waitingOnBackgroundConversationIds: [],
            conversationsWithSteps: []
        },
        lastEvent: null,
        conversations: {}
    })

    // User-selected conversation ID in the expanded view ("" = auto highest priority)
    property string selectedConversationId: ""

    // Celebration hold state (keeps finished agent visible for 2s so orb & bar celebrate cleanly)
    property var celebratingConversation: null
    property bool isCelebrating: celebratingConversation !== null

    // Monotonic tick for staleness checks (only runs while active agents exist)
    property double _nowMs: Date.now()

    readonly property int revision: state.revision || 0
    readonly property var summary: state.summary || ({})

    // Signals for Dynamic Island peek banners & micro-animations
    signal stepCompleted(string conversationId, string stepTitle, int doneCount, int totalCount)
    signal agentCompleted(string conversationId, string label, string detail)
    signal questionAsked(string conversationId, string toolCallId, string questionText)

    property bool _hydrated: false
    property var _prevSnapshots: ({})
    property var _seenQuestions: ({})
    property var _recentDoneEmitMs: ({})

    function _isStale(conv, maxAgeMs) {
        if (!conv) return true;
        const ts = conv.updatedAtMs || 0;
        if (ts <= 0) return false;
        return (root._nowMs - ts) > maxAgeMs;
    }

    function _isActiveConv(conv) {
        if (!conv || conv.isSubagent) return false;
        if (conv.status === "needs_input") return !_isStale(conv, 30 * 60 * 1000);
        if (conv.status === "running") return !_isStale(conv, 10 * 60 * 1000);
        if (conv.waitingOnBackground) return !_isStale(conv, 15 * 60 * 1000);
        if (conv.status === "error") return !_isStale(conv, 12 * 1000);
        return false;
    }

    function _rankConv(c) {
        if (!c) return -1;
        if (c.status === "needs_input") return 4;
        if (c.status === "error") return 3;
        if (c.status === "running") return 2;
        if (c.waitingOnBackground) return 1;
        return 0;
    }

    // Active top-level conversations sorted by urgency then recency
    readonly property var activeAgents: {
        const _t = _nowMs;
        const map = state.conversations || {};
        const list = [];
        const keys = Object.keys(map);
        for (let i = 0; i < keys.length; i++) {
            const c = map[keys[i]];
            if (_isActiveConv(c)) list.push(c);
        }
        list.sort((a, b) => {
            const diff = _rankConv(b) - _rankConv(a);
            if (diff !== 0) return diff;
            return (b.updatedAtMs || 0) - (a.updatedAtMs || 0);
        });
        return list;
    }

    readonly property bool hasActiveAgents: activeAgents.length > 0 || isCelebrating

    readonly property var primaryAgent: {
        if (activeAgents.length > 0) {
            if (selectedConversationId !== "") {
                for (let i = 0; i < activeAgents.length; i++) {
                    if (activeAgents[i].conversationId === selectedConversationId) {
                        return activeAgents[i];
                    }
                }
            }
            return activeAgents[0];
        }
        if (celebratingConversation) return celebratingConversation;
        return null;
    }

    readonly property var secondaryAgents: {
        if (activeAgents.length <= 1 || !primaryAgent) return [];
        const pid = primaryAgent.conversationId;
        return activeAgents.filter(c => c.conversationId !== pid);
    }

    // Compact orb visual state for the primary agent: "thinking" | "tool" | "needs_input" | "error" | "done"
    readonly property string primaryOrbState: {
        if (isCelebrating && activeAgents.length === 0) return "done";
        const c = primaryAgent;
        if (!c) return "idle";
        if (c.status === "error" || c.attentionReason === "error" || c.attentionReason === "limit_reached" || c.attentionReason === "hook_terminated") {
            return "error";
        }
        if (c.status === "needs_input" || c.pendingQuestion || c.pendingReview) {
            return "needs_input";
        }
        const tools = c.activeTools ? Object.keys(c.activeTools) : [];
        if (tools.length > 0) return "tool";
        return "thinking";
    }

    function selectAgent(convId) {
        selectedConversationId = convId || "";
    }

    function subagentsFor(rootId) {
        if (!rootId) return [];
        const map = state.conversations || {};
        const out = [];
        const keys = Object.keys(map);
        for (let i = 0; i < keys.length; i++) {
            const c = map[keys[i]];
            if (c && c.isSubagent && c.rootConversationId === rootId) out.push(c);
        }
        out.sort((a, b) => (b.updatedAtMs || 0) - (a.updatedAtMs || 0));
        return out;
    }

    function workspaceLabel(conv) {
        if (!conv) return "Antigravity";
        const path = (conv.workspacePaths && conv.workspacePaths.length > 0)
            ? conv.workspacePaths[0]
            : (conv.cwd || "");
        if (!path) return "Antigravity";
        const clean = path.replace(/\/+$/, "");
        const idx = clean.lastIndexOf("/");
        return idx >= 0 ? (clean.slice(idx + 1) || "Antigravity") : clean;
    }

    function threadTitle(conv) {
        if (!conv) return "Antigravity";
        const t = (conv.title && typeof conv.title === "string") ? conv.title.trim() : "";
        if (t !== "") return t;
        const p = (conv.preview && typeof conv.preview === "string") ? conv.preview.trim() : "";
        if (p !== "") return p;
        const inp = (conv.lastUserInput && typeof conv.lastUserInput === "string")
            ? conv.lastUserInput.replace(/\s+/g, " ").trim()
            : "";
        if (inp !== "") return inp.length > 60 ? (inp.slice(0, 59).trim() + "…") : inp;
        return workspaceLabel(conv);
    }

    function prettyModelName(raw) {
        if (!raw || typeof raw !== "string") return "";
        const s = raw.trim();
        if (!s) return "";
        const low = s.toLowerCase();
        if (low.indexOf("neon") !== -1) {
            const tier = low.indexOf("xhigh") !== -1 ? " XHigh" : (low.indexOf("high") !== -1 ? " High" : (low.indexOf("low") !== -1 ? " Low" : ""));
            return "Neon" + tier;
        }
        if (low.indexOf("carbon") !== -1) return "Carbon";
        if (low.indexOf("hydrogen") !== -1) return "Hydrogen";
        if (low.indexOf("helium") !== -1) return "Helium";
        if (low.indexOf("opus") !== -1) {
            const m = s.match(/opus[- _]?(\d+(?:[.-]\d+)?)/i);
            return m ? ("Opus " + m[1].replace("-", ".")) : "Opus";
        }
        if (low.indexOf("sonnet") !== -1) {
            const m = s.match(/sonnet[- _]?(\d+(?:[.-]\d+)?)/i);
            return m ? ("Sonnet " + m[1].replace("-", ".")) : "Sonnet";
        }
        if (low.indexOf("gemini") !== -1) {
            const cleaned = s.replace(/^gemini[- _]*/i, "").replace(/[-_]+/g, " ");
            return "Gemini " + cleaned.replace(/\b\w/g, ch => ch.toUpperCase());
        }
        return s.replace(/[-_]+/g, " ").replace(/\b\w/g, ch => ch.toUpperCase());
    }

    function _basename(p) {
        if (!p || typeof p !== "string") return "";
        const clean = p.replace(/\/+$/, "");
        const idx = clean.lastIndexOf("/");
        return idx >= 0 ? clean.slice(idx + 1) : clean;
    }

    function _shortPath(p, conv) {
        if (!p || typeof p !== "string") return "";
        const roots = (conv && Array.isArray(conv.workspacePaths)) ? conv.workspacePaths : [];
        for (let i = 0; i < roots.length; i++) {
            const r = (roots[i] || "").replace(/\/+$/, "");
            if (r && p.indexOf(r + "/") === 0) {
                return p.slice(r.length + 1);
            }
        }
        const home = Quickshell.env("HOME") || "";
        if (home && p.indexOf(home + "/") === 0) {
            return "~/" + p.slice(home.length + 1);
        }
        return p;
    }

    function _formatSingleTool(t, conv) {
        const name = (t.normalizedName || t.name || "tool").toLowerCase();
        const args = (t.args && typeof t.args === "object") ? t.args : {};
        const startedAtMs = t.startedAtMs || t.timestampMs || 0;

        if (name === "run_command" || name === "bash" || name === "shell") {
            return {
                kind: "tool",
                icon: "terminal",
                primary: args.toolSummary || "Running command",
                secondary: (args.CommandLine || args.command || "").replace(/\s+/g, " ").trim(),
                monoSecondary: true,
                startedAtMs: startedAtMs
            };
        }
        if (name === "edit_file" || name === "write_file" || name === "multi_replace_file_content" || name === "replace_file_content") {
            const path = args.Path || args.TargetFile || args.path || "";
            const verb = (name === "write_file") ? "Writing " : "Editing ";
            return {
                kind: "tool",
                icon: "edit_note",
                primary: verb + (_basename(path) || "file"),
                secondary: _shortPath(path, conv),
                monoSecondary: true,
                startedAtMs: startedAtMs
            };
        }
        if (name === "read_file" || name === "view_file" || name === "view_file_outline") {
            const path = args.Path || args.AbsolutePath || args.path || "";
            return {
                kind: "tool",
                icon: "visibility",
                primary: "Reading " + (_basename(path) || "file"),
                secondary: _shortPath(path, conv),
                monoSecondary: true,
                startedAtMs: startedAtMs
            };
        }
        if (name === "search_web" || name === "read_url_content") {
            return {
                kind: "tool",
                icon: "travel_explore",
                primary: "Searching the web",
                secondary: args.query || args.Url || "",
                monoSecondary: false,
                startedAtMs: startedAtMs
            };
        }
        if (name.indexOf("search") !== -1 || name.indexOf("grep") !== -1 || name.indexOf("find") !== -1 || name.indexOf("glob") !== -1) {
            return {
                kind: "tool",
                icon: "search",
                primary: "Searching codebase",
                secondary: args.Query || args.Pattern || args.query || args.SearchPath || "",
                monoSecondary: true,
                startedAtMs: startedAtMs
            };
        }
        if (name === "invoke_subagent") {
            const role = args.Role || args.TypeName || "subagent";
            return {
                kind: "tool",
                icon: "smart_toy",
                primary: "Delegating to " + role,
                secondary: (args.Prompt || "").replace(/\s+/g, " ").trim().slice(0, 120),
                monoSecondary: false,
                startedAtMs: startedAtMs
            };
        }
        if (name === "call_mcp_tool") {
            return {
                kind: "tool",
                icon: "extension",
                primary: (args.ServerName || "MCP") + " · " + (args.ToolName || "tool"),
                secondary: "",
                monoSecondary: false,
                startedAtMs: startedAtMs
            };
        }
        const pretty = name.replace(/_/g, " ").replace(/\b\w/g, c => c.toUpperCase());
        return {
            kind: "tool",
            icon: "build",
            primary: args.toolSummary || pretty,
            secondary: args.focus || args.Path || args.Description || "",
            monoSecondary: false,
            startedAtMs: startedAtMs
        };
    }

    function describeNow(conv) {
        if (!conv) {
            return {
                kind: "idle",
                tint: "normal",
                icon: "check_circle",
                primary: "Idle",
                secondary: "",
                monoSecondary: false,
                isThinking: false,
                startedAtMs: 0,
                parallelTools: [],
                questionOptions: []
            };
        }

        if (isCelebrating && activeAgents.length === 0) {
            return {
                kind: "done",
                tint: "primary",
                icon: "check_circle",
                primary: "Done",
                secondary: threadTitle(conv),
                monoSecondary: false,
                isThinking: false,
                startedAtMs: 0,
                parallelTools: [],
                questionOptions: []
            };
        }

        if (conv.pendingQuestion && conv.pendingQuestion.questions && conv.pendingQuestion.questions.length > 0) {
            const q0 = conv.pendingQuestion.questions[0];
            return {
                kind: "question",
                tint: "tertiary",
                icon: "help",
                primary: q0.question || "Agent needs your input",
                secondary: "",
                monoSecondary: false,
                isThinking: false,
                startedAtMs: conv.pendingQuestion.timestampMs || 0,
                parallelTools: [],
                questionOptions: Array.isArray(q0.options) ? q0.options : []
            };
        }

        if (conv.pendingReview) {
            return {
                kind: "review",
                tint: "tertiary",
                icon: "rate_review",
                primary: "Plan ready for review",
                secondary: conv.pendingReview.summary || _basename(conv.pendingReview.path || ""),
                monoSecondary: false,
                isThinking: false,
                startedAtMs: conv.pendingReview.updatedAtMs || 0,
                parallelTools: [],
                questionOptions: []
            };
        }

        if (conv.status === "error" || conv.attentionReason === "error" || conv.attentionReason === "limit_reached" || conv.attentionReason === "hook_terminated") {
            const reasonTitle = conv.attentionReason === "limit_reached"
                ? "Limit reached"
                : (conv.attentionReason === "hook_terminated" ? "Stopped by hook" : "Agent error");
            return {
                kind: "error",
                tint: "error",
                icon: "error",
                primary: reasonTitle,
                secondary: conv.error || conv.terminationReason || "",
                monoSecondary: false,
                isThinking: false,
                startedAtMs: 0,
                parallelTools: [],
                questionOptions: []
            };
        }

        const rawTools = conv.activeTools ? Object.values(conv.activeTools) : [];
        // Filter out pure metadata tools if real tools are running alongside them
        const visibleTools = rawTools.filter(t => {
            const n = (t.normalizedName || t.name || "").toLowerCase();
            return n !== "update_focus" && n !== "update_steps";
        });
        const tools = visibleTools.length > 0 ? visibleTools : rawTools;

        if (tools.length > 1) {
            const chips = [];
            let oldest = 0;
            for (let i = 0; i < tools.length; i++) {
                const f = _formatSingleTool(tools[i], conv);
                if (f.startedAtMs > 0 && (oldest === 0 || f.startedAtMs < oldest)) oldest = f.startedAtMs;
                chips.push({ icon: f.icon, label: f.primary, detail: f.secondary, startedAtMs: f.startedAtMs });
            }
            return {
                kind: "parallel",
                tint: "normal",
                icon: "bolt",
                primary: conv.focus || ("Running " + tools.length + " tools"),
                secondary: "",
                monoSecondary: false,
                isThinking: false,
                startedAtMs: oldest,
                parallelTools: chips,
                questionOptions: []
            };
        }

        if (tools.length === 1) {
            const single = _formatSingleTool(tools[0], conv);
            return {
                kind: "tool",
                tint: "normal",
                icon: single.icon,
                primary: single.primary,
                secondary: single.secondary,
                monoSecondary: single.monoSecondary,
                isThinking: false,
                startedAtMs: single.startedAtMs,
                parallelTools: [],
                questionOptions: []
            };
        }

        if (conv.waitingOnBackground) {
            return {
                kind: "background",
                tint: "normal",
                icon: "hourglass_top",
                primary: "Waiting on background tasks",
                secondary: conv.focus || "",
                monoSecondary: false,
                isThinking: true,
                startedAtMs: 0,
                parallelTools: [],
                questionOptions: []
            };
        }

        return {
            kind: "thinking",
            tint: "normal",
            icon: "neurology",
            primary: conv.focus || "Thinking…",
            secondary: conv.lastThinkingPreview || "",
            monoSecondary: false,
            isThinking: true,
            startedAtMs: 0,
            parallelTools: [],
            questionOptions: []
        };
    }

    function formatTokens(n) {
        if (!n || n <= 0) return "0";
        if (n >= 1000000) return (n / 1000000).toFixed(1) + "M";
        if (n >= 1000) return (n / 1000).toFixed(1) + "k";
        return String(Math.round(n));
    }

    function focusAntigravityWindow() {
        const views = WayfireService.views || [];
        for (let i = 0; i < views.length; i++) {
            const v = views[i];
            if (!v) continue;
            const aid = String(v.app_id || "").toLowerCase();
            const ttl = String(v.title || "").toLowerCase();
            if (aid.indexOf("antigravity") !== -1 || ttl.indexOf("antigravity") !== -1) {
                WayfireService.focusView(v.id);
                ShellState.closePopovers();
                return true;
            }
        }
        ShellState.closePopovers();
        return false;
    }

    function _triggerCelebration(conv) {
        celebratingConversation = conv;
        celebrationTimer.restart();
    }

    function _processTransitions(nextState) {
        const map = (nextState && nextState.conversations) ? nextState.conversations : {};
        const keys = Object.keys(map);
        const now = Date.now();

        if (!_hydrated) {
            const snap = {};
            for (let i = 0; i < keys.length; i++) {
                const c = map[keys[i]];
                if (!c || c.isSubagent) continue;
                snap[c.conversationId] = _makeSnapshot(c);
                if (c.pendingQuestion && c.pendingQuestion.toolCallId) {
                    _seenQuestions[c.conversationId] = c.pendingQuestion.toolCallId;
                }
            }
            _prevSnapshots = snap;
            _hydrated = true;
            return;
        }

        const nextSnaps = {};
        for (let i = 0; i < keys.length; i++) {
            const c = map[keys[i]];
            if (!c || c.isSubagent) continue;
            const id = c.conversationId;
            const prev = _prevSnapshots[id] || null;
            nextSnaps[id] = _makeSnapshot(c);

            // 1. Check ask_question
            if (c.pendingQuestion && c.pendingQuestion.toolCallId && c.pendingQuestion.questions && c.pendingQuestion.questions.length > 0) {
                const tid = c.pendingQuestion.toolCallId;
                if (_seenQuestions[id] !== tid) {
                    _seenQuestions[id] = tid;
                    const qText = c.pendingQuestion.questions[0].question || "Agent asked a question";
                    questionAsked(id, tid, qText);
                }
            } else if (!c.pendingQuestion && _seenQuestions[id]) {
                delete _seenQuestions[id];
            }

            if (!prev) continue;

            // 2. Check newly completed steps
            const curSteps = Array.isArray(c.steps) ? c.steps : [];
            const prevStepMap = prev.stepStatusMap || {};
            const curSum = c.stepsSummary || {};
            const newlyDone = [];
            for (let s = 0; s < curSteps.length; s++) {
                const st = curSteps[s];
                if (st && st.status === "done" && prevStepMap[st.title] !== "done") {
                    newlyDone.push(st.title);
                }
            }

            // 3. Check thread completion vs intermediate step updates.
            // Skip stepCompleted on the last step (curComplete) since it always overlaps with
            // the thread finishing right afterwards, and emit agentCompleted with the thread title
            // only once the turn actually finishes cleanly.
            const curTotal = curSum.total || 0;
            const curComplete = curTotal > 0
                && (curSum.inProgress || 0) === 0
                && (curSum.pending || 0) === 0
                && (curSum.failed || 0) === 0
                && ((curSum.done || 0) + (curSum.skipped || 0)) === curTotal;

            const turnJustFinishedClean = (prev.status === "running" || prev.status === "needs_input")
                && c.status === "idle"
                && !c.needsUser
                && !c.waitingOnBackground
                && (curSum.failed || 0) === 0
                && (curSum.inProgress || 0) === 0
                && (curSum.pending || 0) === 0;

            if (turnJustFinishedClean) {
                const lastEmit = _recentDoneEmitMs[id] || 0;
                if (now - lastEmit > 3500) {
                    _recentDoneEmitMs[id] = now;
                    const title = threadTitle(c);
                    agentCompleted(id, title, title);
                    _triggerCelebration(c);
                }
            } else if (newlyDone.length > 0 && !curComplete) {
                for (let n = 0; n < newlyDone.length; n++) {
                    stepCompleted(id, newlyDone[n], curSum.done || 0, curTotal);
                }
            }
        }
        _prevSnapshots = nextSnaps;
    }

    function _emptyStepsSummary() {
        return {
            total: 0,
            done: 0,
            inProgress: 0,
            pending: 0,
            skipped: 0,
            failed: 0,
            percent: 0.0,
            currentStep: null,
            currentSteps: []
        };
    }

    function _sanitizeConvSteps(c) {
        if (!c || typeof c !== "object") return;
        const steps = Array.isArray(c.steps) ? c.steps : [];
        const sumTotal = (c.stepsSummary && c.stepsSummary.total) ? c.stepsSummary.total : 0;
        if (steps.length === 0 && sumTotal === 0) return;

        const waitingBg = !!c.waitingOnBackground;
        const isStopped = (c.status !== "running" && c.status !== "needs_input" && !waitingBg);
        const stepsTs = c.stepsUpdatedAt ? Date.parse(c.stepsUpdatedAt) : 0;
        const turnStart = c.turnStartedAtMs || 0;
        const staleFromPriorTurn = (!waitingBg && turnStart > 0 && isFinite(stepsTs) && stepsTs > 0 && stepsTs < (turnStart - 1000));

        if (isStopped || staleFromPriorTurn) {
            c.steps = [];
            c.stepsSummary = _emptyStepsSummary();
            c.stepsUpdatedAt = null;
        }
    }

    function _sanitizeState(parsed) {
        if (!parsed || typeof parsed !== "object") return;
        if (parsed.activeConversation) _sanitizeConvSteps(parsed.activeConversation);
        const map = parsed.conversations;
        if (map && typeof map === "object") {
            const keys = Object.keys(map);
            for (let i = 0; i < keys.length; i++) {
                _sanitizeConvSteps(map[keys[i]]);
            }
        }
    }

    function _makeSnapshot(c) {
        const steps = Array.isArray(c.steps) ? c.steps : [];
        const map = {};
        for (let i = 0; i < steps.length; i++) {
            if (steps[i] && steps[i].title) map[steps[i].title] = steps[i].status;
        }
        const sum = c.stepsSummary || {};
        const total = sum.total || 0;
        const complete = total > 0
            && (sum.inProgress || 0) === 0
            && (sum.pending || 0) === 0
            && (sum.failed || 0) === 0
            && ((sum.done || 0) + (sum.skipped || 0)) === total;
        return {
            status: c.status || "idle",
            stepsTotal: total,
            stepsComplete: complete,
            stepStatusMap: map
        };
    }

    function reloadState() {
        _nowMs = Date.now();
        stateFile.reload();
    }

    Timer {
        id: celebrationTimer
        interval: 2100
        repeat: false
        onTriggered: root.celebratingConversation = null
    }

    // Periodic staleness clock (only runs while there are active conversations)
    Timer {
        interval: 15000
        repeat: true
        running: root.activeAgents.length > 0
        onTriggered: root._nowMs = Date.now()
    }

    // Retry watch if ~/.cache/antigravity-state didn't exist yet on startup
    Timer {
        id: missingRetryTimer
        interval: 8000
        repeat: false
        onTriggered: {
            revWatcher.reload();
            stateFile.reload();
        }
    }

    Timer {
        id: reloadDebounce
        interval: 25
        repeat: false
        onTriggered: root.reloadState()
    }

    FileView {
        id: stateFile
        path: root.stateDir + "/state.json"
        preload: true
        onLoaded: {
            const raw = text();
            if (!raw || raw.trim().length === 0) return;
            try {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object") {
                    root._nowMs = Date.now();
                    root._sanitizeState(parsed);
                    root._processTransitions(parsed);
                    root.state = parsed;
                }
            } catch (e) {
                console.warn("AntigravityService: JSON parse failed:", e);
            }
        }
        onLoadFailed: missingRetryTimer.restart()
    }

    FileView {
        id: revWatcher
        path: root.stateDir + "/revision"
        watchChanges: true
        preload: true
        onFileChanged: {
            revWatcher.reload();
            reloadDebounce.restart();
        }
        onLoadFailed: missingRetryTimer.restart()
    }
}
