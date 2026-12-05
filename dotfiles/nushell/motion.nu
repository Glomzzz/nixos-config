# Host commands for the motion keys in motion-keys.nu.
#
# A host command suspends the line editor, and the buffer is only kept if the command puts it back,
# so each motion restores the text with `commandline edit --replace` before setting the cursor.

# Ctrl+Q leaves the shell only when the command line is empty, as fish's __motion_quit does.
def __motion_quit [] {
  if (commandline | str trim | is-empty) { exit }
}

# Cursor offset (0-based, in characters) after a paragraph motion over TEXT from CURSOR, ported from
# fish's __motion_paragraph_target. A paragraph ends at a blank line, as in Vim: forward goes to the
# next blank line after the cursor, or to the end; backward goes to the previous blank line before
# the cursor, or to the start.
def __motion_paragraph_target [direction: string, text: string, cursor: int] {
  let chars = ($text | split chars)
  let n = ($chars | length)
  # 1-based positions of each newline.
  let newlines = ($chars | enumerate | where item == "\n" | get index | each {|i| $i + 1})
  # A line is blank when it is empty: the first line when the text starts with a newline (or is
  # empty), and each line after a newline that is followed by another newline or by the end.
  let first = if ($n == 0 or (1 in $newlines)) { [1] } else { [] }
  let blanks = ($first ++ ($newlines | each {|j| $j + 1} | where {|s| $s > $n or ($s in $newlines)}))
  let p = $cursor + 1
  if $direction == "forward" {
    let hits = ($blanks | where {|s| $s > $p})
    if ($hits | is-empty) { $n } else { ($hits | first) - 1 }
  } else {
    let hits = ($blanks | where {|s| $s < $p})
    if ($hits | is-empty) { 0 } else { ($hits | last) - 1 }
  }
}

def __motion_move_paragraph [direction: string] {
  let text = (commandline)
  let target = (__motion_paragraph_target $direction $text (commandline get-cursor))
  commandline edit --replace $text
  commandline set-cursor $target
}

def __motion_paragraph_backward [] {
  __motion_move_paragraph backward
}

def __motion_paragraph_forward [] {
  __motion_move_paragraph forward
}
