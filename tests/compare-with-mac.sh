#!/bin/bash
# compare-with-mac.sh MAC_LOG HARNESS_RESULTS_DIR : splits a log made by run-on-mac.sh into per-case files and diffs each against the
# harness's scrubbed-run result ($DIR/<case>.scrub.out). Prints counts of differing lines per case. A difference is a place where the
# harness and a real Mac behave differently (or where the real Mac differs by design, e.g. no process listing quirks); read the diff.
LOG=$1; DIR=$2; [ -f "$LOG" ] && [ -d "$DIR" ] || { echo "usage: compare-with-mac.sh MAC_LOG HARNESS_RESULTS_DIR"; exit 2; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
awk -v T="$T" '/^##CASE /{f=T"/"$2".mac"; next} /^##END /{f=""; next} f!=""{print > f}' "$LOG"
for m in "$T"/*.mac; do c=$(basename "$m" .mac); h="$DIR/$c.scrub.out"; [ -f "$h" ] || { echo "no harness result for $c"; continue; }
  sed -e '/^exit of harness:/d' -e 's#dt\.CASE#<W>#g' "$h" > "$T/$c.h"
  n=$(diff "$T/$c.h" "$m" | grep -c '^[<>]'); echo "$c: $n differing lines (harness vs Mac)"; [ "$n" != 0 ] && diff "$T/$c.h" "$m" | head -${SHOW:-0}
done
