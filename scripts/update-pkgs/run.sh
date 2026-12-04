#!/usr/bin/env bash
# Check or update the pinned packages declared in a repository's pkgs/ overlay.
#
#   run.sh [-C REPO] check [PKG...]   report newer versions; REPO is not modified
#   run.sh [-C REPO] update PKG...    rewrite version and hash in REPO, then build
#
# check exits 0 when nothing is newer, 10 when an update exists, 1 on error.
# Nothing is committed, pushed, or deployed: review the diff and commit by hand.
set -e
set -f

here=$(cd "$(dirname "$0")" && pwd)
repo=$(pwd)
if [ "$1" = "-C" ]; then
  repo=$(cd "$2" && pwd)
  shift 2
fi
mode=$1
if [ -n "$mode" ]; then shift; fi
if [ ! -f "$repo/pkgs/default.nix" ]; then
  echo "not a package repository (no pkgs/default.nix): $repo" >&2
  exit 2
fi

# Packages nix-update can handle directly.
AUTO="bun ix phono-core mandible jujutsu phono-fcitx5-addon plannotator logisim-evolution"
# Packages that need an adapter or a passthru before they can be automated.
# clipferry: nix-update crashes in its own git diff when the version is unchanged.
# wivrn: monado has its own rev and hash that must move with the version; expose it first.
MANUAL="cherry-studio cherry-studio-with-desktop clipferry wivrn fff-emacs-helper chinese-word-segmentation zotero"

rc_updates=0
rc_error=0

flags_of() {
  case "$1" in
    bun) printf '%s\n' "-vr bun-v(.*)" ;;
    plannotator) printf '%s\n' "--custom-dep pasteSrc" ;;
    *) printf '\n' ;;
  esac
}

pkg_path() {
  # Repo-relative declaration of package $1: a single file, or a directory with default.nix.
  if [ -d "$repo/pkgs/$1" ]; then echo "pkgs/$1"; else echo "pkgs/$1.nix"; fi
}

pkg_ovr() {
  # File nix-update edits inside checkout $1 for package $2.
  if [ -d "$1/pkgs/$2" ]; then echo "$1/pkgs/$2/default.nix"; else echo "$1/pkgs/$2.nix"; fi
}

nix_update() {
  # $1 checkout to edit, $2 package, $3 extra nix-update flags
  (cd "$1" && UPDATE_REPO="$1" nix shell nixpkgs#nix-update -c nix-update --option pure-eval false \
    -f "$here/default.nix" "$2" --version stable $3 --override-filename "$(pkg_ovr "$1" "$2")")
}

check_one() {
  tmp=$(mktemp -d)
  git clone -q --no-hardlinks "$repo" "$tmp/r"
  if out=$(nix_update "$tmp/r" "$1" "$(flags_of "$1")" 2>&1); then
    line=$(printf '%s\n' "$out" | grep '^Update ' | tail -n 1 || true)
    if ! git -C "$tmp/r" diff --quiet; then
      if [ -z "$line" ]; then line="file changed"; fi
      echo "$1: $line"
      rc_updates=1
    else
      echo "$1: up to date"
    fi
  else
    msg=$(printf '%s\n' "$out" | grep -E 'UpdateError|rror:' | tail -n 1 || true)
    if [ -z "$msg" ]; then msg="see nix-update output"; fi
    echo "$1: ERROR $msg"
    rc_error=1
  fi
  rm -rf "$tmp"
}

update_one() {
  file=$(pkg_path "$1")
  if [ -n "$(git -C "$repo" status --porcelain -- "$file")" ]; then
    echo "$1: $file has uncommitted changes; skipped"
    return 0
  fi
  if ! nix_update "$repo" "$1" "$(flags_of "$1")" >/dev/null 2>&1; then
    echo "$1: nix-update failed; $file reverted"
    git -C "$repo" checkout -- "$file"
    return 0
  fi
  if UPDATE_REPO="$repo" nix build --option pure-eval false --no-link -f "$here/default.nix" "$1" >/dev/null 2>&1; then
    if [ -x "$here/gates/$1.sh" ] && ! "$here/gates/$1.sh" "$repo"; then
      echo "$1: gate failed; $file reverted"
      git -C "$repo" checkout -- "$file"
      return 0
    fi
    echo "$1: built and gated"
    git -C "$repo" --no-pager diff --stat -- "$file"
  else
    echo "$1: build failed; $file reverted"
    git -C "$repo" checkout -- "$file"
  fi
}

run_adapters() {
  while read -r a; do
    rc=0
    out=$("$a" "$repo" 2>&1 </dev/null) || rc=$?
    if [ "$rc" = 0 ]; then
      if [ -n "$out" ]; then echo "$out"; fi
    elif [ "$rc" = 10 ]; then
      echo "$out"
      rc_updates=1
    else
      echo "$(basename "$a") ERROR: $out"
      rc_error=1
    fi
  done < <(
    {
      find "$here/adapters" -maxdepth 1 -name '*.sh'
      if [ -d "$repo/update-pkgs/adapters" ]; then find "$repo/update-pkgs/adapters" -maxdepth 1 -name '*.sh'; fi
    } | sort)
}

discover_lines() {
  # "name<TAB>pkgs/file" for each package the target overlay adds under pkgs/.
  local out
  if ! out=$(UPDATE_REPO="$repo" nix eval --impure --raw --expr "import $here/discover.nix {}" 2>&1); then
    printf '%s\n' "$out" | grep -E 'error' | tail -n 1 >&2
    return 1
  fi
  printf '%s\n' "$out" | sed -E 's#\t/nix/store/[^/]+/#\t#; s#:[0-9]+$##' | awk -F'\t' 'NF == 2 && $2 ~ /^pkgs\//'
}

check_discovered() {
  # Packages the target overlay adds that the fixed lists do not name. A package with
  # an adapter is left to it, a GitHub source is checked with nix-update, and the rest
  # are listed.
  local lines name file
  if ! lines=$(discover_lines); then rc_error=1; return 0; fi
  while IFS=$'\t' read -r name file; do
    [ -n "$name" ] || continue
    case " $AUTO $MANUAL " in *" $name "*) continue ;; esac
    echo "discovered: $name -> $file"
    if [ -f "$here/adapters/$name.sh" ] || [ -f "$repo/update-pkgs/adapters/$name.sh" ]; then
      echo "$name: checked by its adapter"
    elif grep -q 'requireFile' "$repo/$file"; then
      echo "$name: not automated (requireFile; the file must be added to the store)"
    elif grep -q 'github.com' "$repo/$file"; then
      check_one "$name"
    else
      echo "$name: not automated (no GitHub source)"
    fi
  done <<< "$lines"
}

case "$mode" in
  check)
    if [ "$#" -eq 0 ]; then
      for p in $AUTO; do
        if [ -e "$repo/$(pkg_path "$p")" ]; then check_one "$p"; fi
      done
    else
      for p in "$@"; do check_one "$p"; done
    fi
    if [ "$#" -eq 0 ]; then check_discovered; fi
    echo "not automated (need an adapter or passthru): $MANUAL"
    run_adapters
    ;;
  update)
    if [ "$#" -eq 0 ]; then
      echo "update needs one or more package names" >&2
      exit 2
    fi
    for p in "$@"; do update_one "$p"; done
    ;;
  *)
    echo "usage: run.sh [-C REPO] check|update [PKG...]" >&2
    exit 2
    ;;
esac

if [ "$rc_error" = 1 ]; then exit 1; fi
if [ "$rc_updates" = 1 ]; then exit 10; fi
exit 0
