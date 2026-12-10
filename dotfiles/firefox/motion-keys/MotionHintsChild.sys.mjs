// Input hints for the motion-key standard (ryzome decision 0024): C-j focuses the page's only input, or labels
// each visible input with letters (a s d f g first, two letters when there are more than 26) and focuses the
// one whose label is typed. Escape or any other key cancels. MotionKeys.sys.mjs sends "hints".
//
// While the labels are shown, the focused element is blurred: an input method (fcitx5 pinyin) composes letters typed
// into a focused input and never sends them as keydown, so the labels could not be typed. Cancelling refocuses it.

const ALPHABET = "asdfghjklqwertyuiopzxcvbnm";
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
