# pi update warms pi's extension cache once after a successful update, in a background job. Starting pi
# without a session for a few seconds transpiles the extensions into jiti's cache (/tmp/jiti). Every other
# call passes straight through.
def warm-pi [] {
  "" | ^timeout 25 script -qfc "pi --no-session" /dev/null | complete | ignore
}

def --wrapped pi [...args: string] {
  ^pi ...$args
  if (($args | is-not-empty) and (($args | first) == "update") and ($env.LAST_EXIT_CODE == 0)) {
    print "pi: warming the extension cache in the background"
    job spawn { warm-pi } | ignore
  }
}
