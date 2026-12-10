// Unit tests for dotfiles/firefox/motion-keys/Paragraphs.sys.mjs (ryzome decision 0030).
//
//   node tests/firefox-motion-keys/paragraphs.test.mjs
import { nextParagraph, previousParagraph, paragraphRange } from "../../dotfiles/firefox/motion-keys/Paragraphs.sys.mjs";

// Offsets:      0         10        20         31
const text = "aa one\naa two\n\n  \nbb one\nbb two\n\ncc";
const at = (s) => text.indexOf(s);
const cases = [
  ["next from inside a paragraph", nextParagraph(text, at("one")), at("bb one")],
  ["next from a paragraph start", nextParagraph(text, 0), at("bb one")],
  ["next from a blank line", nextParagraph(text, at("\n\n") + 1), at("bb one")],
  ["next from the last paragraph", nextParagraph(text, at("cc")), text.length],
  ["previous from inside", previousParagraph(text, at("bb two") + 3), at("bb one")],
  ["previous from a paragraph start", previousParagraph(text, at("bb one")), 0],
  ["previous from a blank line", previousParagraph(text, at("\n\ncc") + 1), at("bb one")],
  ["previous from the first paragraph", previousParagraph(text, 0), 0],
  ["previous from the end", previousParagraph(text, text.length), at("cc")],
  ["range inside", paragraphRange(text, at("bb two")), [at("bb one"), at("bb two") + 6]],
  ["range on a blank line", paragraphRange(text, at("  ")), [at("bb one"), at("bb two") + 6]],
  ["range of a one-line text", paragraphRange("single", 3), [0, 6]],
  ["range of a blank text", paragraphRange("\n  \n", 1), null],
  ["range on trailing blanks", paragraphRange("aa\n\n", 4), [0, 2]],
  ["next in a one-line text", nextParagraph("single", 2), 6],
  ["previous in a one-line text", previousParagraph("single", 4), 0],
];
let failed = 0;
for (const [name, got, want] of cases) {
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (!ok) {
    failed++;
  }
  console.log((ok ? "ok   " : "FAIL ") + name + (ok ? "" : `: got ${JSON.stringify(got)}, want ${JSON.stringify(want)}`));
}
process.exit(failed ? 1 : 0);
