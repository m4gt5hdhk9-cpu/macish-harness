#!/bin/bash
# run-real-mac-v4.sh : the fourth set of real-Mac cases (FAKE data only): the copy script v3.1 with git settings that try to start programs (a marker program, the built-in daemon, a corrupt object), and its full copy case. env: CASES (names; default all)
HERE=$(cd "$(dirname "$0")" && pwd); SD=$(cd "$HERE/../scripts" && pwd -P)
[ "$(uname)" = Darwin ] || { echo "STOPPED: this runs on a Mac only"; exit 2; }
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "STOPPED: this runs only on a GitHub Actions runner (it deletes folders it made)"; exit 2; }
CASES=${CASES:-"fsmonitor copyout31"}
for c in $CASES; do
  W=$(cd "$(mktemp -d /tmp/rm4.XXXXXX)" && pwd -P); mkdir -p "$W/h0"
  case "$W" in (/private/tmp/*|/tmp/*) ;; (*) echo "STOPPED: work folder $W is not under /tmp"; exit 2;; esac
  echo "##CASE $c"
  ( export W SD HOME="$W/h0" PATH=/usr/bin:/bin:/usr/sbin:/sbin; . "$HERE/lib.sh"; . "$HERE/cases-v3/$c.case"; echo CASE-COMPLETE ) 2>&1 | sed "s#$W#<W>#g"
  echo "##END $c"
  U=$(id -u); for L in com.local.mainvault-backup com.example.probe; do for D in gui user; do launchctl bootout "$D/$U/$L" >/dev/null 2>&1; done; done   # safety net: never leave a job loaded
  chflags -R nouchg "$W" 2>/dev/null; chmod -R u+w "$W" 2>/dev/null; rm -rf "$W"
done
