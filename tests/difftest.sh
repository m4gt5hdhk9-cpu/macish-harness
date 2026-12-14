#!/bin/bash
# difftest.sh CASE...   Runs each case twice inside the Mac-like harness: once with the ORIGINAL script and once with the SCRUBBED copy,
# and compares what they print and what they leave behind. Cases are written in the neutral (scrubbed) vocabulary. For the original run the
# case text is translated back with REVERSE_PL (private, not in this repo); the original's output is translated forward with FORWARD_PL.
# With no private files (FORWARD_PL unset) it runs scrubbed vs scrubbed, which only proves the case is repeatable.
# env: HARNESS (run-macish.sh), ORIG_DIR, SCRUB_DIR, FORWARD_PL, REVERSE_PL, CASES_DIR, RESULTS
HARNESS=${HARNESS:?}; SCRUB_DIR=${SCRUB_DIR:?}; ORIG_DIR=${ORIG_DIR:-$SCRUB_DIR}; CASES_DIR=${CASES_DIR:-$(dirname "$0")/cases}
RESULTS=${RESULTS:-/tmp/difftest-results}; M=${MACISH_HOME:-/opt/macish}
# own process list and user tester (uid 501): the sandbox host's processes (a real "claude", this shell) must not show up in ps/pgrep
ISO="$M/sys/unshare -pf --mount-proc $M/sys/setpriv --reuid=501 --regid=20 --clear-groups $M/sys/env -i HOME=/Users/tester USER=tester LOGNAME=tester SHELL=/bin/zsh LANG=en_US.UTF-8 PATH=/usr/bin:/bin:/usr/sbin:/sbin BASH_ENV=$M/etc/bashenv MACISH_GNU=$M/gnu TERM=xterm-256color TMPDIR=/tmp"
 HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$RESULTS"; PASS=0; FAIL=0
for c in "$@"; do
  for v in orig scrub; do
    if [ "$v" = orig ] && [ -n "$REVERSE_PL" ]; then perl -p "$REVERSE_PL" < "$CASES_DIR/$c.case" > "$RESULTS/$c.$v.case"; perl -p "$REVERSE_PL" < "$HERE/lib.sh" > "$RESULTS/lib.$v.sh"; SD=$ORIG_DIR
    else cp "$CASES_DIR/$c.case" "$RESULTS/$c.$v.case"; cp "$HERE/lib.sh" "$RESULTS/lib.$v.sh"; SD=$SCRUB_DIR; fi
    chmod a+r "$RESULTS"/*
    W=/Users/tester/dt.$c.$v
    timeout 900 "$HARNESS" --root -- $ISO /bin/bash -c "export W=$W SD=$SD LIBF=$RESULTS/lib.$v.sh; rm -rf \$W; mkdir -p \$W; . \$LIBF; . $RESULTS/$c.$v.case; echo CASE-COMPLETE; cd /; rm -rf \$W" > "$RESULTS/$c.$v.raw" 2>&1
    echo "exit of harness: $?" >> "$RESULTS/$c.$v.raw"
    # the harness mount point is case-preserving and lives in /Users; the work folder name differs by version, so hide it
    sed -i "s#dt\.$c\.$v#dt.CASE#g" "$RESULTS/$c.$v.raw"
    if [ "$v" = orig ] && [ -n "$FORWARD_PL" ]; then perl -p "$FORWARD_PL" < "$RESULTS/$c.$v.raw" > "$RESULTS/$c.$v.out"; else cp "$RESULTS/$c.$v.raw" "$RESULTS/$c.$v.out"; fi
  done
  if ! grep -q '^CASE-COMPLETE$' "$RESULTS/$c.orig.out" || ! grep -q '^CASE-COMPLETE$' "$RESULTS/$c.scrub.out"; then FAIL=$((FAIL+1)); echo "BROKEN $c: a run did not reach the end of the case (orig: $(grep -c '^CASE-COMPLETE$' "$RESULTS/$c.orig.out"), scrubbed: $(grep -c '^CASE-COMPLETE$' "$RESULTS/$c.scrub.out"))"
  elif cmp -s "$RESULTS/$c.orig.out" "$RESULTS/$c.scrub.out"; then PASS=$((PASS+1)); echo "SAME   $c ($(wc -l < "$RESULTS/$c.scrub.out") lines compared)";
  else FAIL=$((FAIL+1)); echo "DIFFER $c: $(diff "$RESULTS/$c.orig.out" "$RESULTS/$c.scrub.out" | grep -c '^[<>]') differing lines"; fi
done
echo "cases the same: $PASS; cases that differ: $FAIL"
[ "$FAIL" = 0 ]
