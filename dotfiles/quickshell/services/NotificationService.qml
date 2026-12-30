import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Item {
    id: root

    required property var niri
    property bool centerOpen: false

    property bool dnd: false
    readonly property bool inhibited: niri !== null && niri.isScreensharing

    property var history: []
    property var popups: []
    property int clockTick: 0
    property int copiedOtpId: -1

    // Mutated in place so 250ms ticks and hover toggles never emit popupsChanged.
    property var _popupTimers: ({})
    property var _connectedNotifs: ({})

    readonly property int maxHistory: 50
    readonly property int maxPopups: 4
    readonly property int unreadCount: history.length
    readonly property bool hasUnread: unreadCount > 0

    function extractOtp(summary, body) {
        const text = String(summary || "") + " " + String(body || "");
        const m1 = text.match(/(?:otp|code|verification|verify|pin|2fa|验证码|校验码|动态码)[^\d]{0,16}(\b\d{4,8}\b)/i);
        if (m1 && m1[1])
            return m1[1];
        const m2 = text.match(/(\b\d{4,8}\b)[^\n]{0,20}(?:otp|code|verification|验证码|校验码|动态码)/i);
        if (m2 && m2[1])
            return m2[1];
        return "";
    }

    function isYubiKeyTouch(notif) {
        if (!notif)
            return false;
        const app = String(notif.appName || "").trim().toLowerCase();
        const summary = String(notif.summary || "").toLowerCase();
        return app === "yubikey-touch-detector" || summary.indexOf("requires a yubikey touch") !== -1;
    }

    function computeTimeoutMs(notif, yubikeyTouch) {
        if (yubikeyTouch) {
            const rawYk = Number(notif.expireTimeout || 0);
            if (rawYk > 0) {
                const msYk = rawYk <= 100 ? rawYk * 1000 : rawYk;
                return Math.max(1500, Math.min(60000, Math.round(msYk)));
            }
            return 30000;
        }
        if (notif.urgency === NotificationUrgency.Critical)
            return 0;
        const raw = Number(notif.expireTimeout || 0);
        if (raw > 0) {
            const ms = raw <= 100 ? raw * 1000 : raw;
            return Math.max(1500, Math.min(60000, Math.round(ms)));
        }
        return notif.urgency === NotificationUrgency.Low ? 4000 : 6000;
    }

    function buildActions(notif) {
        const actionList = [];
        if (notif && notif.actions) {
            for (let i = 0; i < notif.actions.length; i++) {
                const a = notif.actions[i];
                if (a && a.identifier !== "default") {
                    actionList.push({
                        identifier: String(a.identifier || ""),
                        text: String(a.text || a.identifier || "Action"),
                        actionObj: a
                    });
                } else if (a && a.identifier === "default" && a.text) {
                    actionList.push({
                        identifier: "default",
                        text: String(a.text),
                        actionObj: a
                    });
                }
            }
        }
        return actionList;
    }

    function urgencyColor(urgency) {
        if (urgency === NotificationUrgency.Critical)
            return "#f38ba8";
        if (urgency === NotificationUrgency.Low)
            return "#6c7086";
        return "#89b4fa";
    }

    function resolveIconSource(entry) {
        if (entry.image && entry.image !== "")
            return entry.image;
        if (entry.appIcon && entry.appIcon !== "") {
            if (entry.appIcon.startsWith("file://") || entry.appIcon.startsWith("image://") || entry.appIcon.startsWith("/"))
                return entry.appIcon.startsWith("/") ? ("file://" + entry.appIcon) : entry.appIcon;
            return Quickshell.iconPath(entry.appIcon, true) || "";
        }
        return "";
    }

    function relativeTime(tsMs) {
        // Bind to clockTick so timestamps refresh calmly every 30s
        const _tick = clockTick;
        const diffSec = Math.max(0, Math.floor((Date.now() - tsMs) / 1000));
        if (diffSec < 45)
            return "just now";
        const mins = Math.floor(diffSec / 60);
        if (mins < 60)
            return mins + "m ago";
        const hrs = Math.floor(mins / 60);
        if (hrs < 24)
            return hrs + "h ago";
        return Math.floor(hrs / 24) + "d ago";
    }

    onCenterOpenChanged: {
        if (centerOpen && popups.length > 0) {
            const active = popups;
            const transientIds = {};
            const transientRefs = [];
            for (let i = 0; i < active.length; i++) {
                const p = active[i];
                delete _popupTimers[p.id];
                if (p.transient) {
                    transientIds[p.id] = true;
                    delete _connectedNotifs[p.id];
                    if (p.ref)
                        transientRefs.push(p.ref);
                }
            }
            popups = [];
            if (Object.keys(transientIds).length > 0)
                history = history.filter(h => !transientIds[h.id]);
            for (let j = 0; j < transientRefs.length; j++) {
                try { transientRefs[j].expire(); } catch (e) {}
            }
        }
    }

    function toggleDnd() {
        dnd = !dnd;
        if (dnd) {
            for (let i = 0; i < popups.length; i++)
                delete _popupTimers[popups[i].id];
            popups = [];
        }
    }

    function setPopupHovered(id, hovered) {
        const st = _popupTimers[id];
        if (st)
            st.paused = !!hovered;
    }

    function expirePopup(id) {
        let entry = null;
        for (let i = 0; i < popups.length; i++) {
            if (popups[i].id === id) {
                entry = popups[i];
                break;
            }
        }
        delete _popupTimers[id];
        if (entry)
            popups = popups.filter(p => p.id !== id);
        if (entry && entry.transient) {
            history = history.filter(h => h.id !== id);
            delete _connectedNotifs[id];
            if (entry.ref) {
                try { entry.ref.expire(); } catch (e) {}
            }
        }
    }

    function dismiss(id) {
        let ref = null;
        let inHistory = false;
        let inPopups = false;
        for (let i = 0; i < history.length; i++) {
            if (history[i].id === id) {
                ref = history[i].ref;
                inHistory = true;
                break;
            }
        }
        for (let j = 0; j < popups.length; j++) {
            if (popups[j].id === id) {
                if (!ref)
                    ref = popups[j].ref;
                inPopups = true;
                break;
            }
        }
        delete _popupTimers[id];
        delete _connectedNotifs[id];
        if (inPopups)
            popups = popups.filter(p => p.id !== id);
        if (inHistory)
            history = history.filter(h => h.id !== id);
        if (ref) {
            try { ref.dismiss(); } catch (e) {}
        }
    }

    function clearAll() {
        const refs = [];
        for (let i = 0; i < history.length; i++) {
            const h = history[i];
            delete _connectedNotifs[h.id];
            if (h.ref)
                refs.push(h.ref);
        }
        for (let j = 0; j < popups.length; j++) {
            const p = popups[j];
            delete _popupTimers[p.id];
            delete _connectedNotifs[p.id];
            if (p.ref && refs.indexOf(p.ref) === -1)
                refs.push(p.ref);
        }
        _popupTimers = ({});
        _connectedNotifs = ({});
        popups = [];
        history = [];
        for (let k = 0; k < refs.length; k++) {
            try { refs[k].dismiss(); } catch (e) {}
        }
    }

    function invokeAction(id, actionObj, resident) {
        if (actionObj) {
            try { actionObj.invoke(); } catch (e) {}
        }
        if (!resident)
            dismiss(id);
    }

    function copyOtp(id, code) {
        if (!code)
            return;
        Quickshell.execDetached(["wl-copy", "--", code]);
        copiedOtpId = id;
        otpResetTimer.restart();
    }

    function updateFromNotif(id, notif) {
        if (!notif)
            return;
        const nextSummary = notif.summary || "";
        const nextBody = notif.body || "";
        const nextApp = notif.appName || "Notification";
        const nextOtp = extractOtp(nextSummary, nextBody);
        const nowTs = Date.now();

        let histChanged = false;
        const nextHist = history.map(h => {
            if (h.id !== id)
                return h;
            if (h.summary === nextSummary && h.body === nextBody && h.appName === nextApp)
                return h;
            histChanged = true;
            return Object.assign({}, h, {
                summary: nextSummary,
                body: nextBody,
                appName: nextApp,
                otpCode: nextOtp,
                timestamp: nowTs
            });
        });
        if (histChanged)
            history = nextHist;

        let popChanged = false;
        const nextPop = popups.map(p => {
            if (p.id !== id)
                return p;
            if (p.summary === nextSummary && p.body === nextBody && p.appName === nextApp)
                return p;
            popChanged = true;
            return Object.assign({}, p, {
                summary: nextSummary,
                body: nextBody,
                appName: nextApp,
                otpCode: nextOtp,
                timestamp: nowTs
            });
        });
        if (popChanged)
            popups = nextPop;
    }

    function handleClosed(id, reason) {
        delete _popupTimers[id];
        delete _connectedNotifs[id];

        let popFound = false;
        for (let i = 0; i < popups.length; i++) {
            if (popups[i].id === id) {
                popFound = true;
                break;
            }
        }
        if (popFound)
            popups = popups.filter(p => p.id !== id);

        const keepReason = (reason === NotificationCloseReason.CloseRequested || reason === NotificationCloseReason.Expired);
        let histIdx = -1;
        for (let j = 0; j < history.length; j++) {
            if (history[j].id === id) {
                histIdx = j;
                break;
            }
        }
        if (histIdx !== -1) {
            const h = history[histIdx];
            if (h.keepOnClose && keepReason) {
                const nextHist = history.slice();
                nextHist[histIdx] = Object.assign({}, h, { ref: null, actions: [] });
                history = nextHist;
            } else {
                history = history.filter(item => item.id !== id);
            }
        }
    }

    function handleIncoming(notif) {
        if (!notif)
            return;
        const yubikeyTouch = isYubiKeyTouch(notif);
        const isTransient = !!notif.transient && !yubikeyTouch;
        if (!isTransient)
            notif.tracked = true;

        const timeoutMs = computeTimeoutMs(notif, yubikeyTouch);
        const entry = {
            id: notif.id,
            appName: notif.appName || "Notification",
            appIcon: notif.appIcon || "",
            image: notif.image || "",
            summary: notif.summary || "",
            body: notif.body || "",
            urgency: notif.urgency,
            timestamp: Date.now(),
            timeoutMs: timeoutMs,
            resident: !!notif.resident,
            transient: isTransient,
            keepOnClose: yubikeyTouch,
            otpCode: extractOtp(notif.summary, notif.body),
            actions: buildActions(notif),
            ref: notif
        };

        if (_connectedNotifs[entry.id] !== notif) {
            const nid = entry.id;
            try {
                notif.closed.connect(reason => root.handleClosed(nid, reason));
            } catch (e) {}
            try {
                notif.summaryChanged.connect(() => root.updateFromNotif(nid, notif));
            } catch (e) {}
            try {
                notif.bodyChanged.connect(() => root.updateFromNotif(nid, notif));
            } catch (e) {}
            _connectedNotifs[nid] = notif;
        }

        // Replace existing entry with same ID (updates) and prepend newest first
        if (!isTransient) {
            const nextHist = [entry].concat(history.filter(h => h.id !== entry.id));
            if (nextHist.length > maxHistory)
                nextHist.length = maxHistory;
            history = nextHist;
        }

        if (!dnd && !inhibited && !centerOpen) {
            _popupTimers[entry.id] = { remainingMs: timeoutMs, paused: false };
            const nextPop = [entry].concat(popups.filter(p => p.id !== entry.id));
            if (nextPop.length > maxPopups) {
                for (let i = maxPopups; i < nextPop.length; i++)
                    delete _popupTimers[nextPop[i].id];
                nextPop.length = maxPopups;
            }
            popups = nextPop;
        }
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        inlineReplySupported: false

        onNotification: notif => root.handleIncoming(notif)
    }

    // 250ms expiry check mutates _popupTimers in place and reassigns popups only on expiry.
    Timer {
        interval: 250
        running: root.popups.length > 0
        repeat: true
        onTriggered: {
            const expired = [];
            const expiredIds = {};
            for (let i = 0; i < root.popups.length; i++) {
                const p = root.popups[i];
                const st = root._popupTimers[p.id];
                if (p.timeoutMs <= 0 || !st || st.paused)
                    continue;
                st.remainingMs -= 250;
                if (st.remainingMs <= 0) {
                    delete root._popupTimers[p.id];
                    expiredIds[p.id] = true;
                    expired.push(p);
                }
            }
            if (expired.length === 0)
                return;

            root.popups = root.popups.filter(p => !expiredIds[p.id]);

            let histDirty = false;
            const dropHist = {};
            const refsToExpire = [];
            for (let j = 0; j < expired.length; j++) {
                const e = expired[j];
                if (e.transient === true) {
                    dropHist[e.id] = true;
                    histDirty = true;
                    delete root._connectedNotifs[e.id];
                    if (e.ref)
                        refsToExpire.push(e.ref);
                }
            }
            if (histDirty)
                root.history = root.history.filter(h => !dropHist[h.id]);
            for (let k = 0; k < refsToExpire.length; k++) {
                try { refsToExpire[k].expire(); } catch (err) {}
            }
        }
    }

    // Refresh relative timestamps every 30s only while visible
    Timer {
        interval: 30000
        running: root.popups.length > 0 || root.centerOpen
        repeat: true
        onTriggered: root.clockTick += 1
    }

    Timer {
        id: otpResetTimer
        interval: 1800
        repeat: false
        onTriggered: root.copiedOtpId = -1
    }
}
