#!/bin/bash
# run-real-mac-v2.sh : the second set of real-Mac cases (FAKE data only). Meant for a real macOS runner (system bash 3.2).
# Differences from run-on-mac.sh: the LaunchAgent case really installs, loads, kickstarts and unloads a schedule (all inside a fake home folder),
# and there are cases for the notes copy/lock scripts and for how chmod and chflags behave. Every case prints between ##CASE and ##END lines.
# Prints no user names, host names or environment values. env: CASES (names; default all)
HERE=$(cd "$(dirname "$0")" && pwd); SD=$(cd "$HERE/../scripts" && pwd -P)
[ "$(uname)" = Darwin ] || { echo "STOPPED: this runs on a Mac only"; exit 2; }
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "STOPPED: this runs only on a GitHub Actions runner (it deletes folders it made)"; exit 2; }
CASES=${CASES:-"launchdprobe launchagent lockprobe copylock"}
for c in $CASES; do
  W=$(cd "$(mktemp -d /tmp/rm2.XXXXXX)" && pwd -P); mkdir -p "$W/h0"
  case "$W" in (/private/tmp/*|/tmp/*) ;; (*) echo "STOPPED: work folder $W is not under /tmp"; exit 2;; esac
  echo "##CASE $c"
  ( export W SD HOME="$W/h0" PATH=/usr/bin:/bin:/usr/sbin:/sbin; . "$HERE/lib.sh"; . "$HERE/cases-v2/$c.case"; echo CASE-COMPLETE ) 2>&1 | sed "s#$W#<W>#g"
  echo "##END $c"
  U=$(id -u); for L in com.local.mainvault-backup com.example.probe; do for D in gui user; do launchctl bootout "$D/$U/$L" >/dev/null 2>&1; done; done   # safety net: never leave a job loaded
  chflags -R nouchg "$W" 2>/dev/null; chmod -R u+w "$W" 2>/dev/null; rm -rf "$W"
done
