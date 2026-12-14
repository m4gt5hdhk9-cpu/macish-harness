#!/bin/bash
# copy-daily-notes-v4.1.sh <source daily-notes folder> <work folder> <vault root>   (all three REQUIRED)
# FAKE data only. Not reviewed. The vault root is REQUIRED, and path overlap checks ignore upper/lower case (APFS is case-insensitive by default). Tested on bash 5 and bash 3.2.57.
# It only READS the source folder. Everything it creates goes under the work folder, and ONLY after every check below has passed:
#   - both paths are resolved to their real locations (cd -P / pwd -P), so a trailing slash, //, a relative source or a symlinked parent cannot hide an overlap;
#   - the work folder may not be, be inside, or contain the source or the vault root (compared case-insensitively);
#   - the work folder itself, and any daily/ Out-dir/ digests/ weekly/ that already exist inside it, may not be symlinks;
#   - an existing work folder must be empty or carry this script's marker file (.digest-work-v4); anything else is refused.
# Then it copies ONLY regular files named yyyy-mm-dd.md (no symlinks, folders, FIFOs, other names), makes the copies read-only, and prints progress and counts only (never names).
set -u
die() { echo "STOPPED: $1" >&2; exit 2; }
SRC="${1:-}"; W="${2:-}"; VAULT="${3:-}"
[ -n "$SRC" ] && [ -n "$W" ] && [ -n "$VAULT" ] || die "usage: copy-daily-notes-v4.1.sh <source daily folder> <work folder> <vault root> (all three required)"
case "$W" in /*) ;; *) die "work folder must be an absolute path" ;; esac
case "/$W/" in */../*|*/./*) die "work folder path may not contain . or .. parts" ;; esac
while [ "${W%/}" != "$W" ] && [ "$W" != "/" ]; do W="${W%/}"; done
[ "$W" != "/" ] || die "work folder cannot be /"
canon() { ( cd -P "$1" 2>/dev/null && pwd -P ); }
S1="$SRC"; while [ "${S1%/}" != "$S1" ] && [ "$S1" != "/" ]; do S1="${S1%/}"; done
[ ! -L "$S1" ] || die "source folder is a symlink"
[ -d "$SRC" ] || die "source folder missing"
SC="$(canon "$SRC")" || die "cannot resolve source folder"
[ -n "$SC" ] || die "cannot resolve source folder"
# resolve the work folder even if it does not exist yet: find the deepest existing ancestor, resolve that, add the rest
[ ! -L "$W" ] || die "work folder is a symlink"
P="$W"; REST=""
while [ ! -e "$P" ]; do
  [ ! -L "$P" ] || die "a dangling symlink is in the work folder path"
  REST="/${P##*/}$REST"; P="${P%/*}"; [ -n "$P" ] || P="/"
done
[ -d "$P" ] || die "work folder path runs through a file"
PC="$(canon "$P")" || die "cannot resolve work folder path"
if [ "$PC" = "/" ]; then WC="$REST"; else WC="$PC$REST"; fi
[ -n "$WC" ] || die "work folder cannot be /"
inside() { a="$(printf '%s/' "$1" | tr 'A-Z' 'a-z')"; b="$(printf '%s' "$2" | tr 'A-Z' 'a-z')"; case "$a" in "$b"/*) return 0 ;; esac; return 1; }   # inside A B: A is B or below B
if inside "$WC" "$SC"; then die "work folder is the source folder or inside it"; fi
if inside "$SC" "$WC"; then die "source folder is the work folder or inside it"; fi
[ -d "$VAULT" ] || die "vault root missing"
VC="$(canon "$VAULT")" || die "cannot resolve vault root"
if inside "$WC" "$VC"; then die "work folder is inside the vault"; fi
if inside "$VC" "$WC"; then die "vault is inside the work folder"; fi
MARK=".digest-work-v4"
if [ -d "$WC" ]; then
  if [ ! -e "$WC/$MARK" ]; then
    [ -z "$(ls -A "$WC" 2>/dev/null)" ] || die "work folder exists, is not empty and is not from this script (no marker file)"
  fi
  for s in daily Out-dir Out-dir/digests Out-dir/weekly "$MARK"; do
    [ ! -L "$WC/$s" ] || die "a symlink is inside the work folder where a folder should be"
  done
fi
# ---- all checks passed: only now create anything
mkdir -p "$WC/daily" "$WC/Out-dir/digests" "$WC/Out-dir/weekly" || { echo "cannot create work folders" >&2; exit 1; }
[ -e "$WC/$MARK" ] || echo "digest work folder (copy of daily notes + Out-dir); safe to delete" > "$WC/$MARK" || { echo "cannot write marker" >&2; exit 1; }
total=0
for f in "$SC"/*; do [ -e "$f" ] || [ -L "$f" ] || continue; total=$((total+1)); done
echo "start: $total items in the source folder (only plain yyyy-mm-dd.md files are copied)"
copied=0; skipped=0; failed=0; seen=0
for f in "$SC"/*; do
  [ -e "$f" ] || [ -L "$f" ] || continue
  seen=$((seen+1))
  if [ $((seen % 500)) -eq 0 ]; then echo "progress: $seen of $total checked | copied $copied"; fi
  n="${f##*/}"
  if [ -L "$f" ] || [ ! -f "$f" ]; then skipped=$((skipped+1)); continue; fi
  case "$n" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9].md) ;;
    *) skipped=$((skipped+1)); continue ;;
  esac
  dst="$WC/daily/$n"
  if [ -L "$dst" ]; then failed=$((failed+1)); continue; fi
  [ -e "$dst" ] && chmod u+w "$dst" 2>/dev/null
  if cp -p "$f" "$dst" 2>/dev/null && chmod a-w "$dst" 2>/dev/null; then copied=$((copied+1)); else failed=$((failed+1)); fi
done
stale=0
for d in "$WC"/daily/*; do [ -e "$d" ] || continue; [ -e "$SC/${d##*/}" ] || stale=$((stale+1)); done
echo "done: copied: $copied | skipped (not a plain yyyy-mm-dd.md file): $skipped | failed: $failed | stale copies in work folder: $stale"
[ "$failed" -eq 0 ] || echo "some copies failed: if the work folder was locked, run lock-digests-v4.1.sh unlock first" >&2
[ "$failed" -eq 0 ]
