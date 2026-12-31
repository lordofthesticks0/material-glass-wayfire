pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pam

// Shared Material Glass session lock state, PAM authentication, and lock-scoped Antigravity tracking.
// Antigravity visibility rules:
//   (a) Agent active when locked (or starts while locked) -> shown live; if it finishes while locked,
//       persists in `completedWhileLocked` as "Done" until unlock.
//   (b) Agent already finished before locking -> NOT in activeAgents at lock time -> widget stays hidden.
Singleton {
    id: root

    property bool locked: false
    property bool secure: false
    property double lockedAtMs: 0
    property bool graceActive: false
    property bool _graceArmed: false

    // Auth state shared across all monitor lock surfaces
    property string passwordBuffer: ""
    property bool authenticating: false
    property string errorText: ""
    property int failedAttempts: 0
    property int shakeSeq: 0
    property string _pendingPassword: ""

    // Lock-scoped Antigravity tracking (cleared on lock & unlock)
    property var completedWhileLocked: []
    property var _seenActiveWhileLocked: ({})
    property var _activeMetaCache: ({})

    // Combined lock-screen agent list: active agents first, then agents completed while locked
    readonly property var lockAgentItems: {
        if (!root.locked) return [];
        const active = AntigravityService.activeAgents || [];
        const activeIds = {};
        const out = [];

        for (let i = 0; i < active.length; i++) {
            const c = active[i];
            if (!c || !c.conversationId) continue;
            activeIds[c.conversationId] = true;
            const nowInfo = AntigravityService.describeNow(c);
            const sum = c.stepsSummary || {};
            out.push({
                conversationId: c.conversationId,
                isDone: false,
                outcome: (c.status === "error" || nowInfo.kind === "error")
                    ? "error"
                    : ((c.status === "needs_input" || nowInfo.kind === "question" || nowInfo.kind === "review") ? "needs_input" : "running"),
                workspace: AntigravityService.workspaceLabel(c),
                title: AntigravityService.threadTitle(c),
                model: AntigravityService.prettyModelName(c.modelName || ""),
                activityIcon: nowInfo.icon || "neurology",
                activityPrimary: nowInfo.primary || "Working…",
                activitySecondary: nowInfo.secondary || "",
                activityMono: !!nowInfo.monoSecondary,
                isThinking: !!nowInfo.isThinking,
                stepsDone: sum.done || 0,
                stepsTotal: sum.total || 0,
                stepsPercent: (typeof sum.percent === "number") ? sum.percent : (sum.total > 0 ? (sum.done || 0) / sum.total : 0),
                startedAtMs: c.turnStartedAtMs || c.startedAtMs || 0,
                finishedAtMs: 0,
                durationMs: 0,
                conv: c
            });
        }

        const doneList = root.completedWhileLocked || [];
        for (let j = 0; j < doneList.length; j++) {
            const d = doneList[j];
            if (!d || !d.conversationId || activeIds[d.conversationId]) continue;
            out.push(d);
        }

        return out;
    }

    readonly property bool hasLockAgents: lockAgentItems.length > 0

    readonly property int activeAgentCount: {
        let n = 0;
        for (let i = 0; i < lockAgentItems.length; i++) {
            if (!lockAgentItems[i].isDone) n++;
        }
        return n;
    }

    readonly property int doneAgentCount: {
        let n = 0;
        for (let i = 0; i < lockAgentItems.length; i++) {
            if (lockAgentItems[i].isDone) n++;
        }
        return n;
    }

    function _cacheConvMeta(c) {
        if (!c || !c.conversationId) return;
        const sum = c.stepsSummary || {};
        const prev = _activeMetaCache[c.conversationId] || {};
        const total = (sum.total && sum.total > 0) ? sum.total : (prev.stepsTotal || 0);
        const done = (sum.total && sum.total > 0) ? (sum.done || 0) : (prev.stepsDone || 0);
        _activeMetaCache[c.conversationId] = {
            conversationId: c.conversationId,
            workspace: AntigravityService.workspaceLabel(c),
            title: AntigravityService.threadTitle(c),
            model: AntigravityService.prettyModelName(c.modelName || ""),
            startedAtMs: c.turnStartedAtMs || prev.startedAtMs || c.startedAtMs || 0,
            stepsDone: done,
            stepsTotal: total
        };
    }

    function _recordCompletedAgent(convId, outcome, fallbackTitle, fallbackDetail) {
        if (!root.locked || !convId) return;
        const map = (AntigravityService.state && AntigravityService.state.conversations)
            ? AntigravityService.state.conversations
            : {};
        const c = map[convId] || null;
        const cached = _activeMetaCache[convId] || {};
        const nowMs = Date.now();
        const started = (c && c.turnStartedAtMs > 0)
            ? c.turnStartedAtMs
            : (cached.startedAtMs || 0);
        const durMs = (c && c.turnDurationMs > 0)
            ? c.turnDurationMs
            : (started > 0 ? Math.max(0, nowMs - started) : 0);
        const stepsTotal = cached.stepsTotal || 0;
        const stepsDone = (outcome === "done" && stepsTotal > 0)
            ? stepsTotal
            : (cached.stepsDone || 0);

        const entry = {
            conversationId: convId,
            isDone: true,
            outcome: outcome || "done",
            workspace: (c ? AntigravityService.workspaceLabel(c) : "") || cached.workspace || "Antigravity",
            title: (c ? AntigravityService.threadTitle(c) : "") || fallbackTitle || cached.title || "Task finished",
            model: (c ? AntigravityService.prettyModelName(c.modelName || "") : "") || cached.model || "",
            activityIcon: outcome === "error" ? "error" : "check_circle",
            activityPrimary: outcome === "error" ? "Stopped with error" : "Completed while locked",
            activitySecondary: fallbackDetail || (c && c.error ? String(c.error) : ""),
            activityMono: false,
            isThinking: false,
            stepsDone: stepsDone,
            stepsTotal: stepsTotal,
            stepsPercent: outcome === "done" ? 1.0 : (stepsTotal > 0 ? stepsDone / stepsTotal : 0),
            startedAtMs: started,
            finishedAtMs: nowMs,
            durationMs: durMs,
            conv: null
        };

        const next = [];
        for (let i = 0; i < completedWhileLocked.length; i++) {
            if (completedWhileLocked[i].conversationId !== convId) {
                next.push(completedWhileLocked[i]);
            }
        }
        next.unshift(entry);
        completedWhileLocked = next;
    }

    function _syncLockedAgents() {
        if (!root.locked) return;
        const active = AntigravityService.activeAgents || [];
        const activeSet = {};
        for (let i = 0; i < active.length; i++) {
            const c = active[i];
            if (!c || !c.conversationId) continue;
            activeSet[c.conversationId] = true;
            _seenActiveWhileLocked[c.conversationId] = true;
            _cacheConvMeta(c);
        }

        // If a previously completed agent became active again, remove it from completedWhileLocked
        let filtered = null;
        for (let j = 0; j < completedWhileLocked.length; j++) {
            if (activeSet[completedWhileLocked[j].conversationId]) {
                if (!filtered) filtered = completedWhileLocked.filter(item => !activeSet[item.conversationId]);
                break;
            }
        }
        if (filtered) completedWhileLocked = filtered;

        // Catch any agent that was active while locked and left activeAgents (clean idle or expired error)
        const map = (AntigravityService.state && AntigravityService.state.conversations)
            ? AntigravityService.state.conversations
            : {};
        const seenIds = Object.keys(_seenActiveWhileLocked);
        for (let k = 0; k < seenIds.length; k++) {
            const id = seenIds[k];
            if (activeSet[id]) continue;
            let alreadyDone = false;
            for (let m = 0; m < completedWhileLocked.length; m++) {
                if (completedWhileLocked[m].conversationId === id) {
                    alreadyDone = true;
                    break;
                }
            }
            if (alreadyDone) continue;
            const conv = map[id];
            const isErr = conv && (conv.status === "error" || conv.attentionReason === "error" || conv.attentionReason === "limit_reached" || conv.attentionReason === "hook_terminated");
            _recordCompletedAgent(id, isErr ? "error" : "done", "", isErr && conv ? (conv.error || conv.terminationReason || "") : "");
        }
    }

    function lock(fromIdle) {
        if (root.locked) return;
        ShellState.closePopovers();
        if (pam.active) pam.abort();
        pamWatchdog.stop();

        passwordBuffer = "";
        _pendingPassword = "";
        authenticating = false;
        errorText = "";
        failedAttempts = 0;
        completedWhileLocked = [];
        _seenActiveWhileLocked = {};
        _activeMetaCache = {};

        // Snapshot ONLY agents actively running/needing input right now.
        // Agents that already finished before locking are excluded (case b).
        const active = AntigravityService.activeAgents || [];
        for (let i = 0; i < active.length; i++) {
            const c = active[i];
            if (!c || !c.conversationId) continue;
            _seenActiveWhileLocked[c.conversationId] = true;
            _cacheConvMeta(c);
        }

        lockedAtMs = Date.now();
        const graceSec = (fromIdle && ShellConfig.idleLockGraceSec > 0) ? ShellConfig.idleLockGraceSec : 0;
        graceActive = graceSec > 0;
        _graceArmed = false;
        if (graceActive) {
            graceArmTimer.restart();
            graceTimer.interval = Math.round(graceSec * 1000);
            graceTimer.restart();
        } else {
            graceArmTimer.stop();
            graceTimer.stop();
        }

        locked = true;
    }

    function tryGraceUnlock() {
        if (!locked || !graceActive || !_graceArmed || authenticating) return false;
        unlock();
        return true;
    }

    function unlock() {
        if (pam.active) pam.abort();
        pamWatchdog.stop();
        graceArmTimer.stop();
        graceTimer.stop();

        _pendingPassword = "";
        passwordBuffer = "";
        authenticating = false;
        errorText = "";
        failedAttempts = 0;
        graceActive = false;
        _graceArmed = false;
        completedWhileLocked = [];
        _seenActiveWhileLocked = {};
        _activeMetaCache = {};
        locked = false;
    }

    function submitPassword() {
        if (!locked || authenticating) return;
        if (passwordBuffer.length === 0) {
            shakeSeq += 1;
            return;
        }
        graceActive = false;
        _graceArmed = false;
        graceArmTimer.stop();
        graceTimer.stop();

        _pendingPassword = passwordBuffer;
        passwordBuffer = "";
        authenticating = true;
        errorText = "";

        if (pam.active) pam.abort();
        const started = pam.start();
        if (!started) {
            _pendingPassword = "";
            authenticating = false;
            errorText = "Authentication service unavailable";
            shakeSeq += 1;
            return;
        }
        pamWatchdog.restart();
    }

    PamContext {
        id: pam
        configDirectory: "/etc/pam.d"
        config: "hyprlock"
        user: SystemService.userName

        onPamMessage: {
            if (responseRequired) {
                const pw = root._pendingPassword;
                root._pendingPassword = "";
                pam.respond(pw);
            } else if (messageIsError && message && message.trim() !== "") {
                root.errorText = message.trim();
            }
        }

        onCompleted: result => {
            pamWatchdog.stop();
            root._pendingPassword = "";
            root.authenticating = false;

            if (result === PamResult.Success) {
                root.unlock();
            } else {
                root.failedAttempts += 1;
                root.errorText = (result === PamResult.MaxTries)
                    ? "Too many attempts — try again"
                    : "Incorrect password";
                root.shakeSeq += 1;
            }
        }

        onError: err => {
            pamWatchdog.stop();
            root._pendingPassword = "";
            root.authenticating = false;
            root.errorText = "Auth error (" + PamError.toString(err) + ")";
            root.shakeSeq += 1;
        }
    }

    Timer {
        id: pamWatchdog
        interval: 15000
        repeat: false
        onTriggered: {
            if (root.authenticating) {
                if (pam.active) pam.abort();
                root._pendingPassword = "";
                root.authenticating = false;
                root.errorText = "Authentication timed out";
                root.shakeSeq += 1;
            }
        }
    }

    // Small settle delay before grace unlock activates so the idle transition itself doesn't cancel it
    Timer {
        id: graceArmTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.locked && root.graceActive) root._graceArmed = true;
        }
    }

    Timer {
        id: graceTimer
        interval: 2000
        repeat: false
        onTriggered: {
            root.graceActive = false;
            root._graceArmed = false;
        }
    }

    Connections {
        target: AntigravityService

        function onActiveAgentsChanged() {
            if (root.locked) root._syncLockedAgents();
        }

        function onStateChanged() {
            if (root.locked) root._syncLockedAgents();
        }

        function onAgentCompleted(conversationId, label, detail) {
            if (!root.locked) return;
            root._recordCompletedAgent(conversationId, "done", label, "");
        }
    }
}
