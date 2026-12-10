// Input hints for the motion-key standard (ryzome decision 0024): C-j focuses the page's only input, or labels
// each visible input with letters (a s d f g first, two letters when there are more than 26) and focuses the
// one whose label is typed. Escape or any other key cancels. MotionKeys.sys.mjs sends "hints".
//
// While the labels are shown, the focused element is blurred: an input method (fcitx5 pinyin) composes letters typed
// into a focused input and never sends them as keydown, so the labels could not be typed. Cancelling refocuses it.

// The same actor moves by blank-line paragraphs in the focused text box or editable region (ryzome decision
// 0030): MotionKeys.sys.mjs sends "paragraph" with op next, previous or select.

import { nextParagraph, previousParagraph, paragraphRange } from "resource://motionkeys/Paragraphs.sys.mjs";

const ALPHABET = "asdfghjklqwertyuiopzxcvbnm";

// The text of an editable region for paragraph motion, and where each text node and <br> sits in it.
function flatten(win, host) {
  const parts = [];
  let text = "";
  const breakLines = (n) => {
    if (!text) {
      return;
    }
    let have = text.length - text.replace(/\n+$/, "").length;
    while (have < n) {
      text += "\n";
      have++;
    }
  };
  const walk = (node) => {
    if (node.nodeType === 3) {
      parts.push({ node, at: text.length });
      text += node.data;
      return;
    }
    if (node.nodeType !== 1) {
      return;
    }
    if (node.localName === "br") {
      parts.push({ node, at: text.length });
      text += "\n";
      return;
    }
    const display = win.getComputedStyle(node)?.display ?? "inline";
    if (display === "none") {
      return;
    }
    const block = !display.startsWith("inline") && display !== "contents";
    const lines = node.localName === "p" ? 2 : 1;
    if (block) {
      breakLines(lines);
    }
    for (const child of node.childNodes) {
      walk(child);
    }
    if (block) {
      breakLines(lines);
    }
  };
  for (const child of host.childNodes) {
    walk(child);
  }
  return { text, parts };
}
const SKIP_TYPES = new Set(["hidden", "submit", "button", "reset", "image", "checkbox", "radio", "file", "range", "color"]);
const SELECTOR = 'input, textarea, select, [contenteditable=""], [contenteditable="true"]';

export class MotionHintsChild extends JSWindowActorChild {
  receiveMessage(msg) {
    switch (msg.name) {
      case "hints":
        return this.show();
      // The next three serve the self-test in MotionKeys.sys.mjs.
      case "labels":
        return this.hints ? this.hints.map((h) => h.label) : [];
      case "press":
        this.onKey({ key: msg.data.key, ctrlKey: false, altKey: false, metaKey: false, preventDefault() {}, stopPropagation() {}, stopImmediatePropagation() {} });
        return null;
      case "active":
        return this.document.activeElement?.id ?? null;
      case "focus":
        this.document.getElementById(msg.data.id)?.focus();
        return null;
      case "paragraph":
        return this.paragraph(msg.data.op, Boolean(msg.data.extend));
      case "caret": {
        const el = this.document.activeElement;
        return el && typeof el.selectionStart === "number" ? [el.selectionStart, el.selectionEnd] : null;
      }
      case "setCaret": {
        const el = this.document.getElementById(msg.data.id);
        el.value = msg.data.value;
        el.focus();
        el.setSelectionRange(msg.data.pos, msg.data.pos);
        return null;
      }
    }
    return null;
  }

  didDestroy() {
    this.cancel();
  }

  inputs() {
    const win = this.contentWindow;
    const vw = win.innerWidth;
    const vh = win.innerHeight;
    return [...this.document.querySelectorAll(SELECTOR)].filter((el) => {
      if (el.disabled || el.readOnly || (el.localName === "input" && SKIP_TYPES.has(el.type))) {
        return false;
      }
      const r = el.getBoundingClientRect();
      if (r.width <= 0 || r.height <= 0 || r.bottom < 0 || r.right < 0 || r.top > vh || r.left > vw) {
        return false;
      }
      const style = win.getComputedStyle(el);
      return style.visibility !== "hidden" && style.display !== "none";
    });
  }

  labels(n) {
    if (n <= ALPHABET.length) {
      return [...ALPHABET.slice(0, n)];
    }
    const out = [];
    for (const a of ALPHABET) {
      for (const b of ALPHABET) {
        out.push(a + b);
      }
    }
    return out.slice(0, n);
  }

  focus(el) {
    el.focus();
    if (typeof el.setSelectionRange === "function") {
      try {
        const end = el.value.length;
        el.setSelectionRange(end, end);
      } catch (e) {}
    }
  }

  show() {
    this.cancel();
    const found = this.inputs();
    if (found.length === 0) {
      return 0;
    }
    if (found.length === 1) {
      this.focus(found[0]);
      return 1;
    }
    const doc = this.document;
    const active = doc.activeElement;
    if (active && active !== doc.body && active !== doc.documentElement) {
      this.previous = active;
      active.blur();
    }
    const layer = doc.createElement("div");
    layer.style.cssText = "position:fixed;inset:0;pointer-events:none;z-index:2147483647;";
    const names = this.labels(found.length);
    this.hints = found.map((el, i) => {
      const r = el.getBoundingClientRect();
      const tag = doc.createElement("span");
      tag.textContent = names[i];
      tag.style.cssText =
        `position:fixed;left:${Math.max(0, r.left)}px;top:${Math.max(0, r.top)}px;` +
        "padding:0 3px;font:bold 12px monospace;color:#000;background:#ffd54f;border:1px solid #c49000;border-radius:3px;";
      layer.appendChild(tag);
      return { el, label: names[i], tag };
    });
    (doc.body || doc.documentElement).appendChild(layer);
    this.layer = layer;
    this.typed = "";
    this.listener = (e) => this.onKey(e);
    this.contentWindow.addEventListener("keydown", this.listener, true);
    return found.length;
  }

  onKey(e) {
    if (!this.hints || ["Shift", "Control", "Alt", "Meta"].includes(e.key)) {
      return;
    }
    e.preventDefault();
    e.stopPropagation();
    e.stopImmediatePropagation();
    if (e.key.length !== 1 || e.ctrlKey || e.altKey || e.metaKey) {
      this.cancel();
      return;
    }
    this.typed += e.key.toLowerCase();
    const left = this.hints.filter((h) => h.label.startsWith(this.typed));
    const exact = left.find((h) => h.label === this.typed);
    if (exact) {
      const el = exact.el;
      this.previous = null;
      this.cancel();
      this.focus(el);
      return;
    }
    if (left.length === 0) {
      this.cancel();
      return;
    }
    for (const h of this.hints) {
      h.tag.style.opacity = h.label.startsWith(this.typed) ? "1" : "0.3";
    }
  }

  // Moves the caret, or the selection's moving end when extend is set, by blank-line paragraphs. Returns false when
  // nothing editable has focus.
  paragraph(op, extend) {
    const doc = this.document;
    const el = doc.activeElement;
    if (el && (el.localName === "textarea" || el.localName === "input")) {
      try {
        return this.paragraphInField(el, op, extend);
      } catch (e) {
        // Input types without a text selection (email, number) throw on selectionStart.
        return false;
      }
    }
    if (el?.isContentEditable || doc.designMode === "on") {
      return this.paragraphInEditable(op, extend);
    }
    return false;
  }

  paragraphInField(el, op, extend) {
    const text = el.value;
    const back = el.selectionDirection === "backward";
    const focus = back ? el.selectionStart : el.selectionEnd;
    const anchor = back ? el.selectionEnd : el.selectionStart;
    if (op === "select") {
      const r = paragraphRange(text, focus);
      if (r) {
        el.setSelectionRange(r[0], r[1], "forward");
      }
      return true;
    }
    const to = op === "next" ? nextParagraph(text, focus) : previousParagraph(text, focus);
    if (!extend) {
      el.setSelectionRange(to, to);
    } else if (to >= anchor) {
      el.setSelectionRange(anchor, to, "forward");
    } else {
      el.setSelectionRange(to, anchor, "backward");
    }
    return true;
  }

  // An editable region is read as text with the same blank-line rule: a <br> or the edge of a block ends a line, and
  // a <p> is set off by a blank line, because a <p> is a paragraph of its own. So Gmail's <div><br></div> is a
  // blank line, and each <p> of a rich editor is one paragraph. Gecko's Selection.modify has no paragraph unit.
  paragraphInEditable(op, extend) {
    const win = this.contentWindow;
    const doc = this.document;
    const sel = win.getSelection();
    if (!sel || sel.rangeCount === 0 || !sel.focusNode) {
      return false;
    }
    let host = doc.designMode === "on" ? doc.body : doc.activeElement;
    while (host?.parentElement?.isContentEditable) {
      host = host.parentElement;
    }
    if (!host) {
      return false;
    }
    const { text, parts } = flatten(win, host);
    const textParts = parts.filter((p) => p.node.nodeType === 3);
    const toText = (node, offset) => {
      if (node.nodeType === 3) {
        const part = textParts.find((p) => p.node === node);
        if (part) {
          return part.at + offset;
        }
      }
      const point = doc.createRange();
      point.setStart(node, offset);
      const after = parts.find((p) => point.comparePoint(p.node, 0) >= 0);
      return after ? after.at : text.length;
    };
    // A text offset as a DOM point; an offset on a line break goes to the start of the next text.
    const toDom = (pos, end) => {
      for (const p of textParts) {
        const len = p.node.data.length;
        if (end ? pos > p.at && pos <= p.at + len : pos >= p.at && pos < p.at + len) {
          return [p.node, pos - p.at];
        }
      }
      const next = textParts.find((p) => p.at >= pos);
      if (next && !end) {
        return [next.node, 0];
      }
      const prev = [...textParts].reverse().find((p) => p.at + p.node.data.length <= pos);
      if (prev) {
        return [prev.node, prev.node.data.length];
      }
      return next ? [next.node, 0] : [host, host.childNodes.length];
    };
    const focus = toText(sel.focusNode, sel.focusOffset);
    if (op === "select") {
      const r = paragraphRange(text, focus);
      if (r) {
        sel.setBaseAndExtent(...toDom(r[0], false), ...toDom(r[1], true));
      }
    } else {
      const to = op === "next" ? nextParagraph(text, focus) : previousParagraph(text, focus);
      const [node, offset] = toDom(to, to === text.length);
      if (extend) {
        sel.extend(node, offset);
      } else {
        sel.collapse(node, offset);
      }
    }
    const shown = sel.focusNode.nodeType === 3 ? sel.focusNode.parentElement : sel.focusNode;
    shown?.scrollIntoView?.({ block: "nearest" });
    return true;
  }

  cancel() {
    if (this.listener) {
      try {
        this.contentWindow.removeEventListener("keydown", this.listener, true);
      } catch (e) {}
    }
    this.layer?.remove();
    const previous = this.previous;
    this.previous = null;
    if (previous?.isConnected) {
      try {
        previous.focus();
      } catch (e) {}
    }
    this.listener = null;
    this.layer = null;
    this.hints = null;
    this.typed = "";
  }
}
