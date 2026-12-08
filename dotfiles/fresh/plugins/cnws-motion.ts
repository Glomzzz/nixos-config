// Word motion for Alt+h and Alt+l. Keys come from dotfiles/motion/keys.json (generated into dotfiles/fresh/config.json).
// Positions are UTF-8 byte offsets. Alt+l stops on a word's last grapheme, then just after it;
// Alt+h stops on the nearest word start behind the caret. Printable ASCII is split here.
// Other text uses word spans from scrollback-word-broker, which splits Han runs with cnws.
// The editor applies a cursor write after the plugin call returns, so each move waits for its
// write before the next queued move reads the caret.

const editor = getEditor();
const MAX_BROKER_BYTES = 4096; // the broker rejects longer requests
const MAX_CACHED_LINES = 64;

type Span = [start: number, last: number, end: number];
type Line = { start: number; words: Span[] | null };

const cache = new Map<string, Line | null>();
const pending = new Map<string, Promise<Line | null>>();
let generation = 0;
let queue: Promise<void> = Promise.resolve();

async function wordSpans(text: string, bytes: number): Promise<Span[] | null> {
  if (/^[\x00-\x7f]*$/.test(text)) {
    return Array.from(text.matchAll(/[a-zA-Z0-9]+/g), (m): Span => {
      const start = m.index ?? 0;
      return [start, start + m[0].length - 1, start + m[0].length];
    });
  }
  if (bytes > MAX_BROKER_BYTES) return null;
  const broker = editor.getEnv("FRESH_WORD_BROKER") ?? "scrollback-word-broker";
  const result = await editor.runOnTarget(broker, ["word-spans", text]);
  return result.code === 0 ? (JSON.parse(result.stdout) as Span[]) : null;
}

async function fetchLine(bufferId: number, line: number): Promise<Line | null> {
  const [start, end] = await Promise.all([editor.getLineStartPosition(line), editor.getLineEndPosition(line)]);
  if (start === null || end === null) return null;
  const text = await editor.getBufferText(bufferId, start, end);
  return { start, words: await wordSpans(text, end - start) };
}

async function loadLine(bufferId: number, line: number): Promise<Line | null> {
  const key = bufferId + ":" + line;
  const cached = cache.get(key);
  if (cached !== undefined) return cached;
  const inflight = pending.get(key);
  if (inflight !== undefined) return inflight;
  const gen = generation;
  const load = fetchLine(bufferId, line).finally(() => {
    if (gen === generation) pending.delete(key);
  });
  pending.set(key, load);
  const entry = await load;
  if (gen === generation) {
    if (cache.size >= MAX_CACHED_LINES) cache.delete(cache.keys().next().value!);
    cache.set(key, entry);
  }
  return entry;
}

function wordStop(words: Span[], at: number, forward: boolean): number | undefined {
  if (forward) {
    const word = words.find(([, , end]) => end > at);
    if (word === undefined) return undefined;
    return at < word[1] ? word[1] : word[2];
  }
  for (let i = words.length - 1; i >= 0; i--) {
    if (words[i][0] < at) return words[i][0];
  }
  return undefined;
}

async function place(bufferId: number, position: number): Promise<void> {
  editor.setBufferCursor(bufferId, position);
  await editor.delay(0);
}

async function moveByWord(forward: boolean): Promise<void> {
  const bufferId = editor.getActiveBufferId();
  const buffer = editor.getBufferInfo(bufferId);
  if (buffer === null) return;
  const gen = generation;
  const origin = editor.getCursorPosition();
  const stillHere = () =>
    gen === generation && editor.getActiveBufferId() === bufferId && editor.getCursorPosition() === origin;
  const fallback = async (): Promise<void> => {
    if (!stillHere()) return;
    editor.executeAction(forward ? "move_word_end" : "move_word_left");
    await editor.delay(0);
  };
  const originLine = editor.getCursorLine();
  const step = forward ? 1 : -1;
  try {
    for (let line = originLine; line >= 0 && (buffer.line_count === null || line < buffer.line_count); line += step) {
      const entry = await loadLine(bufferId, line);
      if (!stillHere()) return;
      if (entry === null || entry.words === null) {
        await fallback();
        return;
      }
      const at = line === originLine ? origin - entry.start : forward ? -Infinity : Infinity;
      const stop = wordStop(entry.words, at, forward);
      if (stop !== undefined) {
        await place(bufferId, entry.start + stop);
        return;
      }
    }
    const edge = forward ? buffer.length : 0;
    if (edge !== origin) await place(bufferId, edge);
  } catch {
    await fallback();
  }
}

registerHandler("cnws_word_forward", () => { queue = queue.then(() => moveByWord(true)).catch(() => {}); });
registerHandler("cnws_word_backward", () => { queue = queue.then(() => moveByWord(false)).catch(() => {}); });
registerHandler("cnws_clear", () => { generation++; cache.clear(); pending.clear(); });
registerHandler("cnws_prefetch", () => {
  const bufferId = editor.getActiveBufferId();
  const line = editor.getCursorLine();
  const lineCount = editor.getBufferInfo(bufferId)?.line_count ?? null;
  for (const delta of [0, 1, -1, 2]) {
    const nearby = line + delta;
    if (nearby < 0 || (lineCount !== null && nearby >= lineCount)) continue;
    void loadLine(bufferId, nearby).catch(() => {});
  }
});
editor.on("buffer_modified", "cnws_clear");
editor.on("cursor_moved", "cnws_prefetch");
editor.registerCommand("Word forward", "Move to the last character of a word, then just after it", "cnws_word_forward", null);
editor.registerCommand("Word backward", "Move to the nearest word start behind the caret", "cnws_word_backward", null);
