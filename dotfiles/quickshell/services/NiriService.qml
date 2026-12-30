import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    property var workspaces: []
    property var windows: []
    property var casts: []
    property var keyboardLayoutNames: []
    property int keyboardLayoutIndex: 0
    property bool overviewOpen: false
    property bool connected: false

    readonly property bool isScreensharing: {
        for (let i = 0; i < casts.length; i++) {
            const c = casts[i];
            if (c && c.is_active !== false)
                return true;
        }
        return false;
    }

    readonly property string focusedOutputName: {
        for (let i = 0; i < workspaces.length; i++) {
            const ws = workspaces[i];
            if (ws && ws.is_focused && ws.output)
                return String(ws.output);
        }
        for (let j = 0; j < windows.length; j++) {
            const w = windows[j];
            if (w && w.is_focused && w.workspace_id !== undefined && w.workspace_id !== null) {
                for (let k = 0; k < workspaces.length; k++) {
                    if (workspaces[k] && workspaces[k].id === w.workspace_id && workspaces[k].output)
                        return String(workspaces[k].output);
                }
            }
        }
        return "";
    }

    readonly property string keyboardLayoutShort: {
        if (keyboardLayoutIndex < 0 || keyboardLayoutIndex >= keyboardLayoutNames.length)
            return "";
        const raw = String(keyboardLayoutNames[keyboardLayoutIndex] || "").trim();
        if (!raw)
            return "";
        const lower = raw.toLowerCase();
        if (lower.startsWith("english"))
            return "US";
        return raw.split(/\s+/)[0].slice(0, 3).toUpperCase();
    }

    function workspacesForOutput(outputName) {
        const list = [];
        for (let i = 0; i < workspaces.length; i++) {
            const ws = workspaces[i];
            if (!outputName || ws.output === outputName)
                list.push(ws);
        }
        list.sort((a, b) => (a.idx ?? 0) - (b.idx ?? 0));
        return list;
    }

    function activeWindowTitleForOutput(outputName) {
        let activeWs = null;
        for (let i = 0; i < workspaces.length; i++) {
            const ws = workspaces[i];
            if (ws.output === outputName && ws.is_active) {
                activeWs = ws;
                break;
            }
        }
        const targetId = activeWs ? activeWs.active_window_id : null;
        if (targetId !== null && targetId !== undefined) {
            for (let j = 0; j < windows.length; j++) {
                if (windows[j].id === targetId)
                    return windows[j].title || windows[j].app_id || "";
            }
        }
        return "";
    }

    function truncateTitle(title, maxLen) {
        const s = String(title || "").trim();
        if (s.length <= maxLen)
            return s;
        return s.slice(0, Math.max(1, maxLen - 1)) + "…";
    }

    function focusWorkspace(idx) {
        Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(idx)]);
    }

    function switchLayout() {
        Quickshell.execDetached(["niri", "msg", "action", "switch-layout", "next"]);
    }

    function quitSession() {
        Quickshell.execDetached(["niri", "msg", "action", "quit"]);
    }

    function spawn(cmd) {
        Quickshell.execDetached(["niri", "msg", "action", "spawn", "--", cmd]);
    }

    function handleEvent(line) {
        const trimmed = String(line || "").trim();
        if (!trimmed)
            return;
        let ev;
        try {
            ev = JSON.parse(trimmed);
        } catch (e) {
            return;
        }
        root.connected = true;

        if (ev.WorkspacesChanged && Array.isArray(ev.WorkspacesChanged.workspaces)) {
            root.workspaces = ev.WorkspacesChanged.workspaces.slice();
        } else if (ev.WorkspaceActivated) {
            const id = ev.WorkspaceActivated.id;
            const focused = !!ev.WorkspaceActivated.focused;
            let targetOutput = "";
            for (let i = 0; i < root.workspaces.length; i++) {
                if (root.workspaces[i].id === id) {
                    targetOutput = root.workspaces[i].output;
                    break;
                }
            }
            root.workspaces = root.workspaces.map(ws => {
                const copy = Object.assign({}, ws);
                if (copy.output === targetOutput)
                    copy.is_active = (copy.id === id);
                if (focused)
                    copy.is_focused = (copy.id === id);
                return copy;
            });
        } else if (ev.WorkspaceUrgencyChanged) {
            const id = ev.WorkspaceUrgencyChanged.id;
            const urgent = !!ev.WorkspaceUrgencyChanged.urgent;
            root.workspaces = root.workspaces.map(ws => ws.id === id ? Object.assign({}, ws, { is_urgent: urgent }) : ws);
        } else if (ev.WorkspaceActiveWindowChanged) {
            const wid = ev.WorkspaceActiveWindowChanged.workspace_id;
            const awid = ev.WorkspaceActiveWindowChanged.active_window_id;
            root.workspaces = root.workspaces.map(ws => ws.id === wid ? Object.assign({}, ws, { active_window_id: awid }) : ws);
        } else if (ev.WindowsChanged && Array.isArray(ev.WindowsChanged.windows)) {
            root.windows = ev.WindowsChanged.windows.slice();
        } else if (ev.WindowOpenedOrChanged && ev.WindowOpenedOrChanged.window) {
            const w = ev.WindowOpenedOrChanged.window;
            let found = false;
            const next = root.windows.map(item => {
                if (item.id === w.id) {
                    found = true;
                    return w;
                }
                if (w.is_focused && item.is_focused)
                    return Object.assign({}, item, { is_focused: false });
                return item;
            });
            if (!found)
                next.push(w);
            root.windows = next;
        } else if (ev.WindowClosed) {
            const id = ev.WindowClosed.id;
            root.windows = root.windows.filter(w => w.id !== id);
        } else if (ev.WindowFocusChanged) {
            const id = ev.WindowFocusChanged.id;
            root.windows = root.windows.map(w => Object.assign({}, w, { is_focused: (w.id === id) }));
        } else if (ev.WindowUrgencyChanged) {
            const id = ev.WindowUrgencyChanged.id;
            const urgent = !!ev.WindowUrgencyChanged.urgent;
            root.windows = root.windows.map(w => w.id === id ? Object.assign({}, w, { is_urgent: urgent }) : w);
        } else if (ev.KeyboardLayoutsChanged && ev.KeyboardLayoutsChanged.keyboard_layouts) {
            const kl = ev.KeyboardLayoutsChanged.keyboard_layouts;
            root.keyboardLayoutNames = Array.isArray(kl.names) ? kl.names.slice() : [];
            root.keyboardLayoutIndex = typeof kl.current_idx === "number" ? kl.current_idx : 0;
        } else if (ev.KeyboardLayoutSwitched) {
            root.keyboardLayoutIndex = typeof ev.KeyboardLayoutSwitched.idx === "number" ? ev.KeyboardLayoutSwitched.idx : 0;
        } else if (ev.CastsChanged && Array.isArray(ev.CastsChanged.casts)) {
            root.casts = ev.CastsChanged.casts.slice();
        } else if (ev.OverviewOpenedOrClosed) {
            root.overviewOpen = !!ev.OverviewOpenedOrClosed.is_open;
        }
    }

    Process {
        id: streamProc
        command: ["niri", "msg", "-j", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: line => root.handleEvent(line)
        }
        onExited: (code, status) => {
            root.connected = false;
            restartTimer.restart();
        }
    }

    Timer {
        id: restartTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (!streamProc.running)
                streamProc.running = true;
        }
    }
}
