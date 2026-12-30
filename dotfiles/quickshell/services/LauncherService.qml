import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property string stateBase: {
        const xdg = String(Quickshell.env("XDG_STATE_HOME") || "");
        if (xdg !== "")
            return xdg;
        const home = String(Quickshell.env("HOME") || "");
        return home !== "" ? (home + "/.local/state") : "";
    }
    readonly property string frecencyDir: stateBase !== "" ? (stateBase + "/quickshell") : ""
    readonly property string frecencyPath: frecencyDir !== "" ? (frecencyDir + "/launcher-frecency.json") : ""

    property var frecency: ({})
    property bool frecencyLoaded: false
    property var pendingSaveJson: ""

    readonly property var allEntries: {
        const raw = DesktopEntries.applications.values;
        const seen = ({});
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            const entry = raw[i];
            if (isFiltered(entry))
                continue;
            const id = String(entry.id || "");
            if (id !== "" && seen[id])
                continue;
            if (id !== "")
                seen[id] = true;
            out.push(entry);
        }
        return out;
    }

    function isFiltered(entry) {
        if (!entry)
            return true;
        if (entry.noDisplay)
            return true;
        const name = String(entry.name || "").trim();
        if (name === "")
            return true;
        const execStr = String(entry.execString || "");
        const cmdStr = entry.command ? entry.command.join(" ") : "";
        const steamRe = /(steam:\/\/rungameid\/|steamapps\/common\/)/i;
        if (steamRe.test(execStr) || steamRe.test(cmdStr))
            return true;
        return false;
    }

    function resolveIcon(iconName) {
        const raw = String(iconName || "").trim();
        if (raw === "")
            return "";
        if (raw.startsWith("file://") || raw.startsWith("image://"))
            return raw;
        if (raw.startsWith("/"))
            return "file://" + raw;
        const resolved = Quickshell.iconPath(raw, true) || "";
        if (resolved === "")
            return "";
        if (resolved.startsWith("/"))
            return "file://" + resolved;
        return resolved;
    }

    function frecencyBonus(id) {
        const rec = frecency[id];
        if (!rec || !rec.count)
            return 0;
        const ageDays = Math.max(0, (Date.now() - Number(rec.last || 0)) / 86400000);
        let mult = 0.5;
        if (ageDays <= 0.17)
            mult = 4.0;
        else if (ageDays <= 1)
            mult = 3.0;
        else if (ageDays <= 7)
            mult = 2.0;
        else if (ageDays <= 30)
            mult = 1.0;
        return Math.min(400, Math.log2(1 + Number(rec.count)) * 42 * mult);
    }

    function isWordBoundary(str, idx) {
        if (idx <= 0)
            return true;
        const ch = str.charAt(idx - 1);
        return ch === " " || ch === "-" || ch === "_" || ch === "." || ch === ":" || ch === "/";
    }

    function fuzzyScoreField(target, q) {
        if (!target || !q)
            return -1;
        const t = String(target).toLowerCase();
        if (t === q)
            return 1000;
        if (t.startsWith(q))
            return 820 - Math.min(180, t.length - q.length);
        const subIdx = t.indexOf(q);
        if (subIdx !== -1) {
            const base = isWordBoundary(t, subIdx) ? 680 : 520;
            return base - Math.min(120, subIdx * 2) - Math.min(120, t.length - q.length);
        }

        let qi = 0;
        let score = 0;
        let consecutive = 0;
        let firstIdx = -1;
        let lastIdx = -1;
        for (let ti = 0; ti < t.length && qi < q.length; ti++) {
            if (t.charAt(ti) === q.charAt(qi)) {
                if (firstIdx === -1)
                    firstIdx = ti;
                score += 12;
                if (isWordBoundary(t, ti))
                    score += 22;
                if (lastIdx !== -1 && ti === lastIdx + 1) {
                    consecutive += 1;
                    score += 18 + Math.min(30, consecutive * 6);
                } else {
                    consecutive = 0;
                    if (lastIdx !== -1)
                        score -= Math.min(10, ti - lastIdx - 1);
                }
                lastIdx = ti;
                qi += 1;
            }
        }
        if (qi !== q.length)
            return -1;
        return Math.max(10, 180 + score - Math.min(80, firstIdx * 2) - Math.min(60, t.length));
    }

    function scoreEntryForToken(entry, token) {
        const name = String(entry.name || "");
        const generic = String(entry.genericName || "");
        const comment = String(entry.comment || "");
        const keywords = entry.keywords ? entry.keywords.join(" ") : "";
        const idClean = String(entry.id || "").replace(/\.desktop$/i, "");

        let best = -1;
        const n = fuzzyScoreField(name, token);
        if (n > best)
            best = n;
        const idScore = fuzzyScoreField(idClean, token);
        if (idScore >= 0 && idScore * 0.78 > best)
            best = idScore * 0.78;
        const g = fuzzyScoreField(generic, token);
        if (g >= 0 && g * 0.72 > best)
            best = g * 0.72;
        const k = fuzzyScoreField(keywords, token);
        if (k >= 0 && k * 0.68 > best)
            best = k * 0.68;
        const c = fuzzyScoreField(comment, token);
        if (c >= 0 && c * 0.48 > best)
            best = c * 0.48;
        return best;
    }

    function entrySubtitle(entry) {
        const nameLower = String(entry.name || "").trim().toLowerCase();
        const generic = String(entry.genericName || "").trim();
        const comment = String(entry.comment || "").trim();
        if (generic !== "" && generic.toLowerCase() !== nameLower)
            return generic;
        if (comment !== "" && comment.toLowerCase() !== nameLower)
            return comment;
        return generic || comment;
    }

    function search(query, limit) {
        const maxItems = limit > 0 ? limit : 60;
        const trimmed = String(query || "").trim();
        const q = trimmed.toLowerCase();
        const list = [];

        if (q === "") {
            for (let i = 0; i < allEntries.length; i++) {
                const e = allEntries[i];
                const id = String(e.id || e.name || "");
                list.push({
                    entry: e,
                    id: id,
                    name: String(e.name || ""),
                    subtitle: entrySubtitle(e),
                    icon: String(e.icon || ""),
                    score: frecencyBonus(id)
                });
            }
            list.sort((a, b) => {
                if (b.score !== a.score)
                    return b.score - a.score;
                return a.name.toLowerCase().localeCompare(b.name.toLowerCase());
            });
            return list.slice(0, maxItems);
        }

        const tokens = q.split(/\s+/).filter(tok => tok.length > 0);
        for (let i = 0; i < allEntries.length; i++) {
            const e = allEntries[i];
            let matchScore = scoreEntryForToken(e, q);
            if (matchScore < 0 && tokens.length > 1) {
                let total = 0;
                let allOk = true;
                for (let t = 0; t < tokens.length; t++) {
                    const ts = scoreEntryForToken(e, tokens[t]);
                    if (ts < 0) {
                        allOk = false;
                        break;
                    }
                    total += ts;
                }
                if (allOk)
                    matchScore = total / tokens.length;
            }
            if (matchScore < 0)
                continue;
            const id = String(e.id || e.name || "");
            const totalScore = matchScore + frecencyBonus(id) * 0.45;
            list.push({
                entry: e,
                id: id,
                name: String(e.name || ""),
                subtitle: entrySubtitle(e),
                icon: String(e.icon || ""),
                score: totalScore
            });
        }

        list.sort((a, b) => {
            if (b.score !== a.score)
                return b.score - a.score;
            return a.name.toLowerCase().localeCompare(b.name.toLowerCase());
        });
        return list.slice(0, maxItems);
    }

    // Safe recursive-descent arithmetic evaluator (never uses eval/Function)
    function formatMathResult(val) {
        if (Math.abs(val) < 1e-12)
            return "0";
        if (Math.abs(val) < 1e15 && Math.abs(val - Math.round(val)) < 1e-11)
            return String(Math.round(val));
        const cleaned = Number(val.toPrecision(12));
        return String(cleaned);
    }

    function evalMath(query) {
        const raw = String(query || "").trim();
        if (raw === "")
            return null;

        const explicit = raw.startsWith("=");
        const expr = explicit ? raw.slice(1).trim() : raw;
        if (expr === "")
            return null;

        if (!/^[0-9a-zA-Z+\-*/%^().\s]+$/.test(expr))
            return null;

        if (!explicit) {
            const hasDigit = /\d/.test(expr);
            const hasOpOrFunc = /[+\-*/%^()]/.test(expr);
            if (!hasDigit || !hasOpOrFunc)
                return null;
        }

        const tokens = [];
        let pos = 0;
        while (pos < expr.length) {
            const ch = expr.charAt(pos);
            if (ch === " " || ch === "\t") {
                pos += 1;
                continue;
            }
            if ((ch >= "0" && ch <= "9") || ch === ".") {
                const start = pos;
                let dotCount = 0;
                while (pos < expr.length) {
                    const c = expr.charAt(pos);
                    if (c === ".") {
                        dotCount += 1;
                        if (dotCount > 1)
                            return null;
                        pos += 1;
                    } else if (c >= "0" && c <= "9") {
                        pos += 1;
                    } else {
                        break;
                    }
                }
                const numStr = expr.slice(start, pos);
                if (numStr === ".")
                    return null;
                const num = Number(numStr);
                if (!isFinite(num))
                    return null;
                tokens.push({ type: "num", value: num });
                continue;
            }
            if ((ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z")) {
                const start = pos;
                while (pos < expr.length) {
                    const c = expr.charAt(pos);
                    if ((c >= "a" && c <= "z") || (c >= "A" && c <= "Z"))
                        pos += 1;
                    else
                        break;
                }
                tokens.push({ type: "ident", value: expr.slice(start, pos).toLowerCase() });
                continue;
            }
            if ("+-*/%^()".indexOf(ch) !== -1) {
                tokens.push({ type: "op", value: ch });
                pos += 1;
                continue;
            }
            return null;
        }

        if (tokens.length === 0)
            return null;

        let idx = 0;
        let valid = true;

        function peek() {
            return idx < tokens.length ? tokens[idx] : null;
        }

        function consume() {
            const tok = tokens[idx];
            idx += 1;
            return tok;
        }

        function parseAddSub() {
            let left = parseMulDiv();
            while (valid) {
                const tok = peek();
                if (tok && tok.type === "op" && (tok.value === "+" || tok.value === "-")) {
                    consume();
                    const right = parseMulDiv();
                    left = tok.value === "+" ? (left + right) : (left - right);
                } else {
                    break;
                }
            }
            return left;
        }

        function parseMulDiv() {
            let left = parseUnary();
            while (valid) {
                const tok = peek();
                if (tok && tok.type === "op" && (tok.value === "*" || tok.value === "/" || tok.value === "%")) {
                    consume();
                    const right = parseUnary();
                    if (tok.value === "*") {
                        left = left * right;
                    } else if (tok.value === "/") {
                        if (right === 0) {
                            valid = false;
                            return 0;
                        }
                        left = left / right;
                    } else {
                        if (right === 0) {
                            valid = false;
                            return 0;
                        }
                        left = left % right;
                    }
                } else {
                    break;
                }
            }
            return left;
        }

        function parseUnary() {
            const tok = peek();
            if (tok && tok.type === "op" && (tok.value === "+" || tok.value === "-")) {
                consume();
                const val = parseUnary();
                return tok.value === "-" ? -val : val;
            }
            return parsePower();
        }

        function parsePower() {
            const base = parsePrimary();
            const tok = peek();
            if (tok && tok.type === "op" && tok.value === "^") {
                consume();
                const exp = parseUnary();
                const res = Math.pow(base, exp);
                if (!isFinite(res)) {
                    valid = false;
                    return 0;
                }
                return res;
            }
            return base;
        }

        function parsePrimary() {
            const tok = peek();
            if (!tok) {
                valid = false;
                return 0;
            }
            if (tok.type === "num") {
                consume();
                return tok.value;
            }
            if (tok.type === "op" && tok.value === "(") {
                consume();
                const val = parseAddSub();
                const close = peek();
                if (!close || close.type !== "op" || close.value !== ")") {
                    valid = false;
                    return 0;
                }
                consume();
                return val;
            }
            if (tok.type === "ident") {
                consume();
                const name = tok.value;
                const next = peek();
                if (next && next.type === "op" && next.value === "(") {
                    consume();
                    const arg = parseAddSub();
                    const close = peek();
                    if (!close || close.type !== "op" || close.value !== ")") {
                        valid = false;
                        return 0;
                    }
                    consume();
                    if (name === "sqrt") {
                        if (arg < 0) {
                            valid = false;
                            return 0;
                        }
                        return Math.sqrt(arg);
                    }
                    if (name === "abs")
                        return Math.abs(arg);
                    if (name === "round")
                        return Math.round(arg);
                    if (name === "floor")
                        return Math.floor(arg);
                    if (name === "ceil")
                        return Math.ceil(arg);
                    valid = false;
                    return 0;
                }
                if (name === "pi")
                    return Math.PI;
                if (name === "e")
                    return Math.E;
                valid = false;
                return 0;
            }
            valid = false;
            return 0;
        }

        const value = parseAddSub();
        if (!valid || idx !== tokens.length || !isFinite(value))
            return null;

        return {
            valid: true,
            expression: expr,
            result: formatMathResult(value)
        };
    }

    function recordLaunch(id) {
        if (!id)
            return;
        const next = Object.assign({}, frecency);
        const prev = next[id] || { count: 0, last: 0 };
        next[id] = {
            count: Number(prev.count || 0) + 1,
            last: Date.now()
        };
        frecency = next;
        saveFrecency();
    }

    function saveFrecency() {
        if (frecencyPath === "" || frecencyDir === "")
            return;
        const payload = JSON.stringify(frecency);
        if (saveProc.running) {
            pendingSaveJson = payload;
            return;
        }
        saveProc.command = [
            "sh",
            "-c",
            'mkdir -p -- "$1" && printf "%s" "$3" > "$2.tmp" && mv -f -- "$2.tmp" "$2"',
            "_",
            frecencyDir,
            frecencyPath,
            payload
        ];
        saveProc.running = true;
    }

    function launch(entry) {
        if (!entry)
            return;
        recordLaunch(String(entry.id || entry.name || ""));
        try {
            entry.execute();
        } catch (err) {
            if (entry.command && entry.command.length > 0)
                Quickshell.execDetached(entry.command);
        }
    }

    function copyCalc(result) {
        const text = String(result === undefined || result === null ? "" : result);
        if (text === "")
            return;
        Quickshell.execDetached(["wl-copy", "--", text]);
    }

    FileView {
        id: frecencyFile
        path: root.frecencyPath
        preload: true
        printErrors: false
        blockLoading: false

        onLoaded: {
            if (root.frecencyLoaded)
                return;
            root.frecencyLoaded = true;
            try {
                const raw = frecencyFile.text();
                if (!raw || raw.trim() === "")
                    return;
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed))
                    root.frecency = parsed;
            } catch (err) {
                root.frecency = ({});
            }
        }

        onLoadFailed: {
            root.frecencyLoaded = true;
        }
    }

    Process {
        id: saveProc
        onExited: {
            if (root.pendingSaveJson !== "") {
                const nextJson = root.pendingSaveJson;
                root.pendingSaveJson = "";
                saveProc.command = [
                    "sh",
                    "-c",
                    'mkdir -p -- "$1" && printf "%s" "$3" > "$2.tmp" && mv -f -- "$2.tmp" "$2"',
                    "_",
                    root.frecencyDir,
                    root.frecencyPath,
                    nextJson
                ];
                saveProc.running = true;
            }
        }
    }
}
