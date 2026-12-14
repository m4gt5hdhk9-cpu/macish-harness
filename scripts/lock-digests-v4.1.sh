#!/bin/bash
# lock-digests-v4.1.sh unlock|run|lock <work folder>
# FAKE data only. Not reviewed. Run as a NORMAL user (root ignores write bits; the script refuses root). Tested on bash 5 and bash 3.2.57.
# Three states of the work folder (folder write bits, which an editing tool cannot get around: file bits alone do not stop it,):
#   unlock : everything owner-writable. Use ONLY right before copy-daily-notes-v4.1.sh.
#   run    : the work folder, daily/, Out-dir/ and the marker file are read-only (no new files, folders or renames anywhere except below);
#            Out-dir/digests and Out-dir/weekly are writable. This is the state DURING the tool run; the hook decides which new digest may be made.
#   lock   : like run, and digests/ weekly/ and the files in them are read-only too. Use after the run and after check-digest passes.
# Order: unlock -> copy -> run -> tool run -> check-digest -> lock.
# It stops a tool, not the owner (who can chmod back). For `chflags uchg` see tests/cases-v2/lockprobe.case. Prints counts only. Refuses symlinks and a missing marker.
set -u
die() { echo "STOPPED: $1" >&2; exit 2; }
[ "$(id -u)" -ne 0 ] || die "do not run as root"
MODE="${1:-}"; W="${2:-}"
case "$MODE" in unlock|run|lock) ;; *) die "usage: lock-digests-v4.1.sh unlock|run|lock <work folder>" ;; esac
case "$W" in /*) ;; *) die "work folder must be an absolute path" ;; esac
[ -d "$W" ] && [ ! -L "$W" ] || die "work folder missing or a symlink"
[ -f "$W/.digest-work-v4" ] && [ ! -L "$W/.digest-work-v4" ] || die "not a work folder made by copy-daily-notes (no marker)"
for d in daily Out-dir Out-dir/digests Out-dir/weekly; do [ -d "$W/$d" ] && [ ! -L "$W/$d" ] || die "folder $d missing or a symlink"; done
n=0
ro() { chmod a-w "$@" || die "chmod failed"; }
rw() { chmod u+w "$@" || die "chmod failed"; }
if [ "$MODE" = unlock ]; then
  rw "$W" "$W/.digest-work-v4" "$W/daily" "$W/Out-dir" "$W/Out-dir/digests" "$W/Out-dir/weekly"
  [ -d "$W/.claude" ] && [ ! -L "$W/.claude" ] && rw "$W/.claude"
else
  for f in "$W"/daily/*; do [ -f "$f" ] && [ ! -L "$f" ] && ro "$f" && n=$((n+1)); done
  if [ -d "$W/.claude" ] && [ ! -L "$W/.claude" ]; then ro "$W/.claude"; fi
  ro "$W/.digest-work-v4" "$W/daily"
  if [ "$MODE" = lock ]; then
    for d in "$W/Out-dir/digests" "$W/Out-dir/weekly"; do
      for f in "$d"/*; do [ -f "$f" ] && [ ! -L "$f" ] && ro "$f" && n=$((n+1)); done
      ro "$d"
    done
  else
    rw "$W/Out-dir/digests" "$W/Out-dir/weekly"
  fi
  ro "$W/Out-dir" "$W"
fi
echo "$MODE done: files made read-only: $n"
