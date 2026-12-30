import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property int maxEntries: 80
    readonly property string cacheDir: {
        const runtime = String(Quickshell.env("XDG_RUNTIME_DIR") || "");
        const base = runtime !== "" ? runtime : "/tmp";
        return base + "/quickshell-clip";
    }

    property var entries: []
    property bool loading: false
    property var thumbStatus: ({})
    property int cacheVersion: 0
    property var decodeQueue: []
    property string activeDecodeId: ""

    function isSafeId(id) {
        return /^\d+$/.test(String(id || ""));
    }

    function parseList(rawText) {
        const lines = String(rawText || "").split(/\r?\n/);
        const out = [];
        const imgRe = /^\[\[\s*binary data\s+.*?\b(png|jpe?g|webp|gif|bmp)\b.*?\]\]$/i;
        for (let i = 0; i < lines.length && out.length < maxEntries; i++) {
            const line = lines[i];
            if (!line)
                continue;
            const tabIdx = line.indexOf("\t");
            if (tabIdx <= 0)
                continue;
            const id = line.slice(0, tabIdx);
            if (!isSafeId(id))
                continue;
            const preview = line.slice(tabIdx + 1);
            const imgMatch = preview.match(imgRe);
            const isImage = !!imgMatch;
            const fmt = isImage ? String(imgMatch[1]).toUpperCase().replace("JPEG", "JPG") : "";
            out.push({
                id: id,
                rawLine: line,
                preview: preview,
                displayText: isImage
                    ? preview.replace(/^\[\[\s*binary data\s+/i, "").replace(/\s*\]\]$/, "")
                    : preview.replace(/\s+/g, " ").trim(),
                isImage: isImage,
                imageFormat: fmt,
                thumbPath: isImage ? (cacheDir + "/" + id + ".png") : ""
            });
        }
        return out;
    }

    function refresh() {
        if (listProc.running)
            return;
        loading = true;
        listProc.running = true;
    }

    function filter(query) {
        const q = String(query || "").trim().toLowerCase();
        if (q === "")
            return entries;
        const out = [];
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            if (e.preview.toLowerCase().indexOf(q) !== -1) {
                out.push(e);
            } else if (e.isImage && ("image " + e.imageFormat.toLowerCase()).indexOf(q) !== -1) {
                out.push(e);
            }
        }
        return out;
    }

    function setThumbState(id, state) {
        const next = Object.assign({}, thumbStatus);
        next[id] = state;
        thumbStatus = next;
    }

    function isThumbReady(id) {
        return thumbStatus[String(id || "")] === "ready";
    }

    function ensureThumbnail(id) {
        const safeId = String(id || "");
        if (!isSafeId(safeId))
            return;
        const cur = thumbStatus[safeId];
        if (cur === "ready" || cur === "loading" || cur === "queued")
            return;
        setThumbState(safeId, "queued");
        const nextQueue = decodeQueue.slice();
        nextQueue.push(safeId);
        decodeQueue = nextQueue;
        pumpDecodeQueue();
    }

    function pumpDecodeQueue() {
        if (decodeProc.running || decodeQueue.length === 0)
            return;
        const nextQueue = decodeQueue.slice();
        const safeId = nextQueue.shift();
        decodeQueue = nextQueue;
        if (!isSafeId(safeId)) {
            pumpDecodeQueue();
            return;
        }
        activeDecodeId = safeId;
        setThumbState(safeId, "loading");
        const target = cacheDir + "/" + safeId + ".png";
        decodeProc.command = [
            "sh",
            "-c",
            'mkdir -p -m 700 -- "$1" && { [ -s "$2" ] || { cliphist decode "$3" > "$2.tmp" && mv -f -- "$2.tmp" "$2"; } || { rm -f -- "$2.tmp"; exit 1; }; }',
            "_",
            cacheDir,
            target,
            safeId
        ];
        decodeProc.running = true;
    }

    function copyEntry(id) {
        const safeId = String(id || "");
        if (!isSafeId(safeId))
            return;
        Quickshell.execDetached([
            "sh",
            "-c",
            'cliphist decode "$1" | wl-copy',
            "_",
            safeId
        ]);
    }

    function deleteEntry(id) {
        const safeId = String(id || "");
        if (!isSafeId(safeId) || deleteProc.running)
            return;
        let line = "";
        for (let i = 0; i < entries.length; i++) {
            if (entries[i].id === safeId) {
                line = entries[i].rawLine;
                break;
            }
        }
        if (line === "")
            return;
        const thumb = cacheDir + "/" + safeId + ".png";
        deleteProc.command = [
            "sh",
            "-c",
            'printf "%s\\n" "$1" | cliphist delete && rm -f -- "$2"',
            "_",
            line,
            thumb
        ];
        deleteProc.running = true;
    }

    function wipe() {
        if (wipeProc.running)
            return;
        decodeQueue = [];
        thumbStatus = ({});
        wipeProc.command = [
            "sh",
            "-c",
            'cliphist wipe && rm -rf -- "$1"',
            "_",
            cacheDir
        ];
        wipeProc.running = true;
    }

    Process {
        id: listProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            id: listStdout
            waitForEnd: true
        }
        onExited: (exitCode) => {
            root.loading = false;
            if (exitCode === 0) {
                root.entries = root.parseList(listStdout.text);
                // Keep ready cache state only for active IDs
                const alive = ({});
                for (let i = 0; i < root.entries.length; i++)
                    alive[root.entries[i].id] = true;
                const nextStatus = ({});
                const keys = Object.keys(root.thumbStatus);
                for (let j = 0; j < keys.length; j++) {
                    if (alive[keys[j]])
                        nextStatus[keys[j]] = root.thumbStatus[keys[j]];
                }
                root.thumbStatus = nextStatus;
            } else {
                root.entries = [];
            }
        }
    }

    Process {
        id: decodeProc
        onExited: (exitCode) => {
            const id = root.activeDecodeId;
            root.activeDecodeId = "";
            if (id !== "") {
                root.setThumbState(id, exitCode === 0 ? "ready" : "error");
                if (exitCode === 0)
                    root.cacheVersion += 1;
            }
            root.pumpDecodeQueue();
        }
    }

    Process {
        id: deleteProc
        onExited: () => root.refresh()
    }

    Process {
        id: wipeProc
        onExited: () => root.refresh()
    }
}
