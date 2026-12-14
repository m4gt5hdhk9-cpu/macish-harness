#!/bin/bash
# lock-digests-v4.3.sh unlock|run|lock <work folder>
# FAKE data only. Not reviewed. v4.3.1: `lock` after `run` works (chmod cannot change a file that already carries the immutable flag, so the flag is cleared first). Run as a NORMAL user (root ignores write bits; the script refuses root). Tested on bash 5 and bash 3.2.57.
# Three states of the work folder:
#   unlock : clears every immutable flag (chflags -R nouchg) and makes the folders owner-writable. Use right before copy-daily-notes-v4.1.sh, and BEFORE deleting or moving the work folder (a flagged folder cannot be deleted).
#   run    : work folder, daily/, Out-dir/, .claude/ and the marker are read-only; every EXISTING file in daily/, digests/ and weekly/ is read-only and (macOS) immutable; digests/ and weekly/ stay writable so today's file can be made. State DURING the tool run.
#   lock   : like run, plus digests/ and weekly/ themselves read-only and (macOS) immutable. Use after the run and after check-digest passes.
# Order: unlock -> copy -> run -> tool run -> check-digest -> lock. run and lock may each be repeated.
# WHAT PROTECTS WHAT: BOTH layers are needed. A read-only FOLDER alone does not stop an in-place edit of a writable file inside it. A read-only FILE alone does not stop a replace-by-rename in a writable folder. File AND folder read-only blocks both. On macOS `chflags uchg` on a finished file also blocks replace/delete in a writable folder (see tests/cases-v3/chflagsprobe.case).
# ro() clears the immutable flag on a target BEFORE chmod and imm() sets it again after, because chmod fails on an already-flagged file. If `chflags -R nouchg` itself fails in unlock, the script stops with the manual fix: run `chflags -R nouchg <work folder>` yourself, then unlock again.
# It stops a tool, not the owner, who can undo chmod or uchg without a password. Prints counts only. Refuses symlinks and a missing marker.
set -u
die() { echo "STOPPED: $1" >&2; exit 2; }
[ "$(id -u)" -ne 0 ] || die "do not run as root"
MODE="${1:-}"; W="${2:-}"
case "$MODE" in unlock|run|lock) ;; *) die "usage: lock-digests-v4.3.1.sh unlock|run|lock <work folder>" ;; esac
case "$W" in /*) ;; *) die "work folder must be an absolute path" ;; esac
[ -d "$W" ] && [ ! -L "$W" ] || die "work folder missing or a symlink"
[ -f "$W/.digest-work-v4" ] && [ ! -L "$W/.digest-work-v4" ] || die "not a work folder made by copy-daily-notes (no marker)"
for d in daily Out-dir Out-dir/digests Out-dir/weekly; do [ -d "$W/$d" ] && [ ! -L "$W/$d" ] || die "folder $d missing or a symlink"; done
n=0; fl=0; HASFLAG=no; command -v chflags >/dev/null 2>&1 && HASFLAG=yes
imm() { [ "$HASFLAG" = yes ] || return 0; chflags uchg "$@" 2>/dev/null && fl=$((fl+$#)) || die "chflags uchg failed"; }
ro() { [ "$HASFLAG" != yes ] || chflags nouchg "$@" 2>/dev/null || die "chflags nouchg failed before chmod"; chmod a-w "$@" || die "chmod failed"; }
rw() { [ "$HASFLAG" != yes ] || chflags nouchg "$@" 2>/dev/null || die "chflags nouchg failed before chmod"; chmod u+w "$@" || die "chmod failed"; }
if [ "$MODE" = unlock ]; then
  [ "$HASFLAG" != yes ] || chflags -R nouchg "$W" 2>/dev/null || die "chflags -R nouchg failed. Fix by hand: chflags -R nouchg \"$W\"  then run unlock again (a flagged folder cannot be deleted or moved)"
  rw "$W" "$W/.digest-work-v4" "$W/daily" "$W/Out-dir" "$W/Out-dir/digests" "$W/Out-dir/weekly"
  [ -d "$W/.claude" ] && [ ! -L "$W/.claude" ] && rw "$W/.claude"
else
  for f in "$W"/daily/*; do [ -f "$f" ] && [ ! -L "$f" ] && ro "$f" && imm "$f" && n=$((n+1)); done
  if [ -d "$W/.claude" ] && [ ! -L "$W/.claude" ]; then ro "$W/.claude"; fi
  ro "$W/.digest-work-v4" "$W/daily"; imm "$W/.digest-work-v4"
  if [ "$MODE" = lock ]; then
    for d in "$W/Out-dir/digests" "$W/Out-dir/weekly"; do
      for f in "$d"/*; do [ -f "$f" ] && [ ! -L "$f" ] && ro "$f" && imm "$f" && n=$((n+1)); done
      ro "$d"; imm "$d"
    done
  else
    rw "$W/Out-dir/digests" "$W/Out-dir/weekly"
    for d in "$W/Out-dir/digests" "$W/Out-dir/weekly"; do for f in "$d"/*; do [ -f "$f" ] && [ ! -L "$f" ] && ro "$f" && imm "$f" && n=$((n+1)); done; done   # finished files from earlier days
  fi
  ro "$W/Out-dir" "$W"; imm "$W/Out-dir"
fi
echo "$MODE done: files made read-only: $n | immutable flags set: $fl$([ "$HASFLAG" = yes ] || echo " (no chflags here: mode bits only)")"
