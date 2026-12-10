// Blank-line paragraphs for the Firefox motion keys (ryzome decision 0030). Plain functions over a string and a
// caret offset, so tests/firefox-motion-keys/paragraphs.test.mjs can run them outside Firefox. A paragraph is a
// run of non-blank lines; a blank line holds only white space. Borrows Emacs forward-paragraph and Vim's }.

// The lines of text as {start, end, blank}; end is the offset of the line's newline, or the text's length.
export function lines(text) {
  const out = [];
  let start = 0;
  for (;;) {
    const nl = text.indexOf("\n", start);
    const end = nl === -1 ? text.length : nl;
    out.push({ start, end, blank: /^\s*$/.test(text.slice(start, end)) });
    if (nl === -1) {
      return out;
    }
    start = nl + 1;
  }
}

function lineAt(ls, pos) {
  let i = 0;
  while (i + 1 < ls.length && ls[i + 1].start <= pos) {
    i++;
  }
  return i;
}

// The start of the next paragraph: past the current non-blank lines and the blank lines after them. The end of
// the text when no paragraph follows.
export function nextParagraph(text, pos) {
  const ls = lines(text);
  let i = lineAt(ls, pos);
  while (i < ls.length && !ls[i].blank) {
    i++;
  }
  while (i < ls.length && ls[i].blank) {
    i++;
  }
  return i < ls.length ? ls[i].start : text.length;
}

// The start of the current paragraph when the caret is inside it, otherwise the start of the previous one. The
// start of the text when no paragraph precedes.
export function previousParagraph(text, pos) {
  const ls = lines(text);
  const here = lineAt(ls, pos);
  let i = here;
  if (!ls[i].blank) {
    while (i > 0 && !ls[i - 1].blank) {
      i--;
    }
    if (ls[i].start < pos) {
      return ls[i].start;
    }
    i--;
  }
  while (i >= 0 && ls[i].blank) {
    i--;
  }
  if (i < 0) {
    return 0;
  }
  while (i > 0 && !ls[i - 1].blank) {
    i--;
  }
  return ls[i].start;
}

// The paragraph around the caret as [start, end]: its first line's start to its last line's end. On a blank line
// it is the next paragraph, or the previous one at the end of the text; null when the text has none.
export function paragraphRange(text, pos) {
  const ls = lines(text);
  let i = lineAt(ls, pos);
  if (ls[i].blank) {
    let j = i;
    while (j < ls.length && ls[j].blank) {
      j++;
    }
    if (j === ls.length) {
      j = i;
      while (j >= 0 && ls[j].blank) {
        j--;
      }
      if (j < 0) {
        return null;
      }
    }
    i = j;
  }
  let s = i;
  while (s > 0 && !ls[s - 1].blank) {
    s--;
  }
  let e = i;
  while (e + 1 < ls.length && !ls[e + 1].blank) {
    e++;
  }
  return [ls[s].start, ls[e].end];
}
