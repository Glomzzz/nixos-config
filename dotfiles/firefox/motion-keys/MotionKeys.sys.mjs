// Firefox side of the motion-key standard (ryzome decisions 0024 and 0026). It runs as privileged browser code,
// loaded by motion-keys.cfg.js, because a release Firefox installs only signed extensions and an extension cannot
// reach the vertical tab list.
//
// keyd sends C-S-F1 for C-h, C-S-F2 for C-j and C-S-F3 for M-a while Firefox has focus (keyd-apps.json):
// - C-S-F1 opens the tab picker. The picked tab is outlined in Firefox's own tab list; C-n and C-p (which keyd
//   sends as F3 and S-F3) and the arrows move it without switching, C-1 to C-9 (sent as A-1 to A-9) pick by
//   position, C-f starts a filter on title and URL, Enter switches, and Escape or C-h again closes it.
// - C-S-F2 shows letter hints on the page's inputs (MotionHintsChild.sys.mjs).
// - C-S-F3 opens the command list: the items of Firefox's menu bar, filtered as you type.
// - C-S-F4 / C-S-F5 (M-J / M-K) move to the next / previous blank-line paragraph in the focused text box or
//   editable region, C-S-F6 / C-S-F7 (the same chords in the selection layer) extend the selection that way, and
//   C-S-F8 (M-7) selects the paragraph (decision 0030, Paragraphs.sys.mjs).

const { setTimeout } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs");

const HTML = "http://www.w3.org/1999/xhtml";
const OVERLAY_ID = "motion-keys-overlay";
const LIST_ROWS = 12;
const CSS = `
#${OVERLAY_ID} {
  position: fixed; top: 56px; left: 50%; transform: translateX(-50%); z-index: 2147483647;
  min-width: 420px; max-width: 70vw; padding: 8px 12px; border-radius: 6px;
  background: Canvas; color: CanvasText; border: 1px solid AccentColor;
  font: menu; white-space: pre; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.3);
}
#${OVERLAY_ID}[hidden] { display: none; }
#${OVERLAY_ID} .motion-keys-head { opacity: 0.7; margin-bottom: 4px; }
#${OVERLAY_ID} .motion-keys-picked { background: SelectedItem; color: SelectedItemText; }
.tabbrowser-tab[motion-picked] .tab-background { outline: 2px solid AccentColor !important; outline-offset: -2px; }
.tabbrowser-tab[motion-dim] { opacity: 0.35; }
`;

let started = false;

export function init() {
  if (started) {
    return;
  }
  started = true;
  ChromeUtils.registerWindowActor("MotionHints", {
    parent: { esModuleURI: "resource://motionkeys/MotionHintsParent.sys.mjs" },
    child: { esModuleURI: "resource://motionkeys/MotionHintsChild.sys.mjs" },
    // Every frame: an editable region often sits in an iframe (mail composers). Hints still label the top page.
    allFrames: true,
    // Web pages run in untrusted processes. The parent half only sends queries and trusts no reply, so the actor
    // may serve them.
    safeForUntrustedWebProcess: true,
  });
  Services.obs.addObserver((win) => attach(win), "browser-delayed-startup-finished");
  for (const win of Services.wm.getEnumerator("navigator:browser")) {
    attach(win);
  }
}

function attach(win) {
  if (win.motionKeys) {
    return;
  }
  const st = { mode: null, filter: "", filtering: false, list: [], index: 0 };
  win.motionKeys = st;
  try {
    win.windowUtils.loadSheetUsingURIString("data:text/css," + encodeURIComponent(CSS), win.windowUtils.AUTHOR_SHEET);
  } catch (e) {
    console.error("motion-keys: style", e);
  }
  win.addEventListener("keydown", (e) => onKey(win, st, e), true);
  // A picker or list must not keep the keyboard after the window loses focus.
  win.addEventListener("deactivate", () => close(win, st));
  const path = Services.env.get("MOTION_KEYS_SELFTEST");
  if (path) {
    selfTest(win, path);
  }
}

// The chord of a key event, as C-A-S-key.
function chord(e) {
  return (e.ctrlKey ? "C-" : "") + (e.altKey ? "A-" : "") + (e.shiftKey ? "S-" : "") + e.key;
}

function consume(e) {
  e.preventDefault();
  e.stopPropagation();
  e.stopImmediatePropagation();
}

function onKey(win, st, e) {
  if (st.mode) {
    handleMode(win, st, e);
    return;
  }
  const k = chord(e);
  if (k === "C-S-F1") {
    consume(e);
    openTabs(win, st);
  } else if (k === "C-S-F2") {
    consume(e);
    hints(win);
  } else if (k === "C-S-F3") {
    consume(e);
    openPalette(win, st);
  } else if (k in PARAGRAPH_KEYS) {
    consume(e);
    paragraph(PARAGRAPH_KEYS[k]);
  }
}

const PARAGRAPH_KEYS = {
  "C-S-F4": { op: "next", extend: false },
  "C-S-F5": { op: "previous", extend: false },
  "C-S-F6": { op: "next", extend: true },
  "C-S-F7": { op: "previous", extend: true },
  "C-S-F8": { op: "select", extend: false },
};

// Paragraph motion in the focused frame. Focus in Firefox's own UI (the address bar) has no content frame, so the
// chord does nothing there.
async function paragraph(args) {
  const wgp = Services.focus.focusedContentBrowsingContext?.currentWindowGlobal;
  if (!wgp) {
    return false;
  }
  try {
    return await wgp.getActor("MotionHints").sendQuery("paragraph", args);
  } catch (e) {
    return false;
  }
}

function handleMode(win, st, e) {
  if (["Shift", "Control", "Alt", "Meta", "AltGraph"].includes(e.key)) {
    return;
  }
  consume(e);
  const k = chord(e);
  const own = st.mode === "tabs" ? "C-S-F1" : "C-S-F3";
  if (k === "Escape" || k === own) {
    close(win, st);
    return;
  }
  if (k === "F3" || k === "ArrowDown" || k === "C-n") {
    move(win, st, st.index + 1);
    return;
  }
  if (k === "S-F3" || k === "ArrowUp" || k === "C-p") {
    move(win, st, st.index - 1);
    return;
  }
  const digit = /^(?:A|C)-([1-9])$/.exec(k);
  if (digit) {
    const n = Number(digit[1]);
    move(win, st, n === 9 ? st.list.length - 1 : n - 1);
    return;
  }
  if (k === "Enter") {
    accept(win, st);
    return;
  }
  if (st.mode === "tabs" && k === "C-f") {
    st.filtering = true;
    render(win, st);
    return;
  }
  if (st.mode === "palette" || st.filtering) {
    if (k === "Backspace") {
      st.filter = st.filter.slice(0, -1);
    } else if (e.key.length === 1 && !e.ctrlKey && !e.altKey) {
      st.filter += e.key;
    } else {
      return;
    }
    refilter(win, st);
  }
}

function matches(text, filter) {
  const t = text.toLowerCase();
  return filter
    .toLowerCase()
    .split(/\s+/)
    .filter(Boolean)
    .every((w) => t.includes(w));
}

function tabText(tab) {
  let url = "";
  try {
    url = tab.linkedBrowser.currentURI.spec;
  } catch (e) {}
  return tab.label + " " + url;
}

function tabList(win, st) {
  return win.gBrowser.visibleTabs.filter((t) => !st.filter || matches(tabText(t), st.filter));
}

function openTabs(win, st) {
  Object.assign(st, { mode: "tabs", filter: "", filtering: false });
  st.list = tabList(win, st);
  st.index = Math.max(0, st.list.indexOf(win.gBrowser.selectedTab));
  render(win, st);
}

// Firefox's menu bar items, as {label, run}. The menu bar exists in the document even while it is hidden.
function commands(win) {
  const out = [];
  for (const menu of win.document.querySelectorAll("#main-menubar > menu")) {
    const top = menu.getAttribute("label") || menu.id;
    for (const item of menu.querySelectorAll("menupopup > menuitem")) {
      const label = item.getAttribute("label");
      if (!label || item.hidden || item.getAttribute("disabled") === "true") {
        continue;
      }
      out.push({ label: top + ": " + label, run: () => item.doCommand() });
    }
  }
  return out;
}

function openPalette(win, st) {
  Object.assign(st, { mode: "palette", filter: "", filtering: true, all: commands(win) });
  st.list = st.all;
  st.index = 0;
  render(win, st);
}

function refilter(win, st) {
  const current = st.list[st.index];
  st.list = st.mode === "tabs" ? tabList(win, st) : st.all.filter((c) => matches(c.label, st.filter));
  const kept = st.list.indexOf(current);
  st.index = kept >= 0 ? kept : 0;
  render(win, st);
}

function move(win, st, index) {
  if (!st.list.length) {
    return;
  }
  const n = st.list.length;
  st.index = ((index % n) + n) % n;
  render(win, st);
}

function accept(win, st) {
  const item = st.list[st.index];
  const mode = st.mode;
  close(win, st);
  if (!item) {
    return;
  }
  if (mode === "tabs") {
    win.gBrowser.selectedTab = item;
  } else {
    item.run();
  }
}

function close(win, st) {
  if (!st.mode) {
    return;
  }
  st.mode = null;
  st.list = [];
  for (const tab of win.gBrowser.tabs) {
    tab.removeAttribute("motion-picked");
    tab.removeAttribute("motion-dim");
  }
  const el = win.document.getElementById(OVERLAY_ID);
  if (el) {
    el.hidden = true;
  }
}

function overlay(win) {
  let el = win.document.getElementById(OVERLAY_ID);
  if (!el) {
    el = win.document.createElementNS(HTML, "div");
    el.id = OVERLAY_ID;
    win.document.documentElement.appendChild(el);
  }
  el.hidden = false;
  el.replaceChildren();
  return el;
}

function line(win, el, text, cls) {
  const row = win.document.createElementNS(HTML, "div");
  row.textContent = text;
  if (cls) {
    row.className = cls;
  }
  el.appendChild(row);
}

function render(win, st) {
  const el = overlay(win);
  const count = st.list.length ? `${st.index + 1}/${st.list.length}` : "0";
  if (st.mode === "tabs") {
    const picked = st.list[st.index];
    for (const tab of win.gBrowser.tabs) {
      tab.toggleAttribute("motion-picked", tab === picked);
      tab.toggleAttribute("motion-dim", !!st.filter && !st.list.includes(tab));
    }
    if (picked) {
      try {
        win.gBrowser.tabContainer.arrowScrollbox.ensureElementIsVisible(picked);
      } catch (e) {
        picked.scrollIntoView({ block: "nearest" });
      }
    }
    const filter = st.filtering ? `  filter: ${st.filter}_` : "  C-f filter";
    line(win, el, `Tabs ${count}${filter}  Enter switch  Esc close`, "motion-keys-head");
    if (picked) {
      line(win, el, picked.label, "motion-keys-picked");
    }
    return;
  }
  line(win, el, `Commands ${count}  > ${st.filter}_`, "motion-keys-head");
  const start = Math.max(0, Math.min(st.index - Math.floor(LIST_ROWS / 2), st.list.length - LIST_ROWS));
  st.list.slice(start, start + LIST_ROWS).forEach((c, i) => {
    line(win, el, c.label, start + i === st.index ? "motion-keys-picked" : "");
  });
}

async function hints(win) {
  const browser = win.gBrowser.selectedBrowser;
  const wgp = browser.browsingContext?.currentWindowGlobal;
  if (!wgp) {
    return 0;
  }
  // The page can take focus only when its browser has it, not while the address bar does.
  browser.focus();
  try {
    return await wgp.getActor("MotionHints").sendQuery("hints");
  } catch (e) {
    // Pages without a content actor (about: pages in the parent process) have no hints.
    return 0;
  }
}

// Runs when MOTION_KEYS_SELFTEST names a file: drives the picker, the command list and the hints with synthetic
// keys, writes the results there as JSON, and quits.
async function selfTest(win, path) {
  const out = {};
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const key = (k, mods = {}) =>
    win.dispatchEvent(new win.KeyboardEvent("keydown", { key: k, bubbles: true, cancelable: true, ...mods }));
  try {
    const g = win.gBrowser;
    const page = (title, body) =>
      "data:text/html," + encodeURIComponent(`<title>${title}</title><body>${body}</body>`);
    const principal = Services.scriptSecurityManager.getSystemPrincipal();
    g.loadURI(Services.io.newURI(page("alpha", "<p>a</p>")), { triggeringPrincipal: principal });
    g.addTab(page("beta", "<p>b</p>"), { triggeringPrincipal: principal });
    // Content actors match web pages, not data: URIs, so the inputs page comes from MOTION_KEYS_SELFTEST_URL.
    const inputsUrl = Services.env.get("MOTION_KEYS_SELFTEST_URL") || page("gamma", '<input id="one"><textarea id="two"></textarea>');
    g.addTab(inputsUrl, { triggeringPrincipal: principal });
    await wait(3000);
    const st = win.motionKeys;
    const picked = () => st.list[st.index]?.label;
    key("F1", { ctrlKey: true, shiftKey: true });
    out.picker_opens = st.mode;
    out.picker_starts_on_selected = picked();
    key("F3");
    out.picker_next = picked();
    out.picker_outline = g.tabs.filter((t) => t.hasAttribute("motion-picked")).map((t) => t.label);
    out.picker_does_not_switch = g.selectedTab.label;
    key("F3", { shiftKey: true });
    out.picker_previous = picked();
    key("9", { altKey: true });
    out.picker_last = picked();
    key("1", { altKey: true });
    out.picker_first = picked();
    key("f", { ctrlKey: true });
    for (const c of "bet") {
      key(c);
    }
    out.picker_filter = picked();
    out.picker_filter_count = st.list.length;
    key("Enter");
    out.picker_switch = g.selectedTab.label;
    out.picker_closed = st.mode;
    key("F3", { ctrlKey: true, shiftKey: true });
    out.palette_opens = st.mode;
    out.palette_size = st.list.length;
    for (const c of "new tab") {
      key(c);
    }
    out.palette_filter = st.list.map((c) => c.label).slice(0, 3);
    key("Escape");
    out.palette_closed = st.mode;
    g.selectedTab = g.tabs.find((t) => t.label === "gamma");
    await wait(500);
    const actor = g.selectedBrowser.browsingContext.currentWindowGlobal.getActor("MotionHints");
    await actor.sendQuery("focus", { id: "two" });
    out.hints_count = await hints(win);
    out.hints_labels = await actor.sendQuery("labels");
    out.hints_blur = await actor.sendQuery("active");
    await actor.sendQuery("press", { key: "Escape" });
    out.hints_cancel_refocus = await actor.sendQuery("active");
    await actor.sendQuery("focus", { id: "one" });
    await hints(win);
    await actor.sendQuery("press", { key: "s" });
    out.hints_focus = await actor.sendQuery("active");
    out.hints_labels_after = await actor.sendQuery("labels");
    // Paragraphs: "aa\naa\n\nbb\nbb\n\ncc" has paragraphs at 0, 7 and 14.
    const para = "aa\naa\n\nbb\nbb\n\ncc";
    const step = async (pos, op, extend) => {
      await actor.sendQuery("setCaret", { id: "two", value: para, pos });
      await actor.sendQuery("paragraph", { op, extend });
      return actor.sendQuery("caret");
    };
    out.paragraph_next = await step(1, "next", false);
    out.paragraph_previous = await step(9, "previous", false);
    out.paragraph_previous_again = await step(7, "previous", false);
    out.paragraph_extend = await step(1, "next", true);
    out.paragraph_select = await step(8, "select", false);
  } catch (e) {
    out.error = String(e) + "\n" + e.stack;
  }
  await IOUtils.writeUTF8(path, JSON.stringify(out, null, 2));
  Services.startup.quit(Services.startup.eForceQuit);
}
