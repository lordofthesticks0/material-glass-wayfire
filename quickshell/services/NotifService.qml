pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root

    property var history: []
    property var toasts: []
    readonly property int unreadCount: history.length

    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: notif => {
            notif.tracked = true;
            const entry = {
                id: notif.id,
                notif: notif,
                appName: notif.appName || "Notification",
                appIcon: notif.appIcon || "",
                summary: notif.summary || "",
                body: notif.body || "",
                image: notif.image || "",
                urgency: notif.urgency,
                time: Qt.formatTime(new Date(), "HH:mm")
            };

            const nextHist = [entry].concat(root.history.filter(n => n.id !== notif.id)).slice(0, 30);
            root.history = nextHist;

            if (!ShellState.dnd || notif.urgency === NotificationUrgency.Critical) {
                const nextToasts = [entry].concat(root.toasts.filter(n => n.id !== notif.id)).slice(0, 4);
                root.toasts = nextToasts;
                scheduleToastDismiss(notif.id, notif.urgency === NotificationUrgency.Critical ? 10000 : 5200);
            }

            notif.closed.connect(() => {
                root.removeToast(notif.id);
            });
        }
    }

    function scheduleToastDismiss(id, ms) {
        const t = Qt.createQmlObject('import QtQuick; Timer { repeat: false }', root);
        t.interval = ms;
        t.triggered.connect(() => {
            root.removeToast(id);
            t.destroy();
        });
        t.start();
    }

    function removeToast(id) {
        toasts = toasts.filter(n => n.id !== id);
    }

    function dismiss(id) {
        const found = history.find(n => n.id === id);
        if (found && found.notif) {
            try { found.notif.dismiss(); } catch (e) {}
        }
        history = history.filter(n => n.id !== id);
        toasts = toasts.filter(n => n.id !== id);
    }

    function clearAll() {
        for (let i = 0; i < history.length; i++) {
            try { if (history[i].notif) history[i].notif.dismiss(); } catch (e) {}
        }
        history = [];
        toasts = [];
    }
}
