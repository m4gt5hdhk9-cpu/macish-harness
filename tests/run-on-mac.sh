#!/bin/bash
# run-on-mac.sh : runs every case on THIS machine with the SCRUBBED scripts (no harness, no private files).
# Meant for a real macOS runner (system bash 3.2). Everything it builds is fake data in a new temp folder; HOME is pointed at an empty
# folder inside it. Prints each case's result between "##CASE name" and "##END name" lines so a log can be split and compared with the
# harness results (tests/compare-with-mac.sh).
# env: SD (folder with the scripts; default ../scripts), SKIP_INSTALL_RUN (set to 1 to skip the one case that loads a schedule), CASES (names; default all)
HERE=$(cd "$(dirname "$0")" && pwd); SD=${SD:-$HERE/../scripts}; SD=$(cd "$SD" && pwd -P)
[ "$(uname)" = Darwin ] || { echo "STOPPED: this runs on a Mac (real macOS runner) only; use difftest.sh in the harness elsewhere"; exit 2; }
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "STOPPED: this runs only on a GitHub Actions runner (it deletes folders it made)"; exit 2; }
export SKIP_INSTALL_RUN=${SKIP_INSTALL_RUN:-1}
CASES=${CASES:-$(cd "$HERE/cases" && ls *.case | sed 's/\.case$//')}
BAD=0
for c in $CASES; do
  W=$(cd "$(mktemp -d /tmp/dt.XXXXXX)" && pwd -P); mkdir -p "$W/h0"
  case "$W" in (/private/tmp/*|/tmp/*) ;; (*) echo "STOPPED: work folder $W is not under /tmp"; exit 2;; esac
  echo "##CASE $c"
  ( export W SD HOME="$W/h0" PATH=/usr/bin:/bin:/usr/sbin:/sbin; . "$HERE/lib.sh"; . "$HERE/cases/$c.case"; echo CASE-COMPLETE ) 2>&1 | sed "s#$W#<W>#g"
  echo "##END $c"
  rm -rf "$W"
done
