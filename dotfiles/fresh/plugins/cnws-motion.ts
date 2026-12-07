// Chinese word motion for Fresh (word-forward and word-backward in dotfiles/motion/keys.json).
// Cut points come from cnws behind scrollback-word-broker: Fresh must run under
// "scrollback-word-broker run", which sets MOTION_WORD_SOCKET. Without it, on lines with no Han
// text, or on lines longer than the broker accepts, the built-in word motion runs instead.
// Each line's boundaries are cached and the cache is cleared on any edit. A key press on a line
// already in the cache makes no async calls; the lines around the cursor are loaded in the background.

const HAN = /[\u3400-\u9fff\uf900-\ufaff]/;
const MAX_LINE_BYTES = 4000; // the broker rejects requests over 4096 bytes

type Line = { start: number; bounds: number[] | null };

let cache = new Map<string, Line>();
let generation = 0;

function utf8Length(s: string): number {
  let n = 0;
  for (const ch of s) {
    const c = ch.codePointAt(0) ?? 0;
    n += c < 0x80 ? 1 : c < 0x800 ? 2 : c < 0x10000 ? 3 : 4;
  }
  return n;
}

// Byte offsets of word starts in text, then 0 and the byte length; null when cnws does not apply.
async function wordBounds(text: string): Promise<number[] | null> {
  if (editor.getEnv("MOTION_WORD_SOCKET") === null) return null;
  if (!HAN.test(text) || utf8Length(text) > MAX_LINE_BYTES) return null;
  const r = await editor.runOnTarget("sh", ["-c", 'printf "%s" "$1" | scrollback-word-broker cuts', "sh", text]);
  if (r.code !== 0) return null;
  const cuts = r.stdout.trim().replace(/^\[|\]$/g, "").split(",").filter((s) => s !== "").map(Number);
  return [0, ...cuts, utf8Length(text)];
}

async function loadLine(bufferId: number, line: number): Promise<Line | null> {
  if (line < 0) return null;
  const key = bufferId + ":" + line;
  const hit = cache.get(key);
  if (hit !== undefined) return hit;
  const gen = generation;
  const [start, end] = await Promise.all([editor.getLineStartPosition(line), editor.getLineEndPosition(line)]);
  if (start === null || end === null || end < start) return null;
  const text = await editor.getBufferText(bufferId, start, end);
  const entry: Line = { start, bounds: await wordBounds(text) };
  if (gen === generation) cache.set(key, entry);
  return entry;
}

function prefetch(bufferId: number, line: number): void {
  if (!cache.has(bufferId + ":" + line)) void loadLine(bufferId, line).catch(() => {});
}

function fallback(forward: boolean): void {
  editor.executeAction(forward ? "move_word_right" : "move_word_left");
}

async function moveByWord(forward: boolean): Promise<void> {
  const bufferId = editor.getActiveBufferId();
  const line = editor.getCursorLine();
  const entry = cache.get(bufferId + ":" + line) ?? (await loadLine(bufferId, line));
  if (entry === null || entry === undefined || entry.bounds === null) return fallback(forward);
  const at = editor.getCursorPosition() - entry.start;
  if (forward) {
    const next = entry.bounds.find((b) => b > at);
    if (next === undefined) return fallback(forward);
    editor.setBufferCursor(bufferId, entry.start + next);
  } else {
    const prev = entry.bounds.filter((b) => b < at).pop();
    if (prev === undefined) return fallback(forward);
    editor.setBufferCursor(bufferId, entry.start + prev);
  }
}

registerHandler("cnws_word_forward", () => { void moveByWord(true); });
registerHandler("cnws_word_backward", () => { void moveByWord(false); });
registerHandler("cnws_clear", () => { generation++; cache = new Map<string, Line>(); });
registerHandler("cnws_prefetch", () => {
  const bufferId = editor.getActiveBufferId();
  const line = editor.getCursorLine();
  for (const d of [0, 1, -1, 2]) prefetch(bufferId, line + d);
});
editor.on("buffer_modified", "cnws_clear");
editor.on("cursor_moved", "cnws_prefetch");
editor.registerCommand("Chinese word forward", "Move to the next word; Han text is segmented by cnws", "cnws_word_forward", null);
editor.registerCommand("Chinese word backward", "Move to the previous word; Han text is segmented by cnws", "cnws_word_backward", null);
