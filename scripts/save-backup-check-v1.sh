#!/bin/bash
# save-backup-check-v1.sh (2026-12-13; FAKE-data tested only; not reviewed; no Mac run)
# Runs the reviewed backup-freshness script (read-only) and saves its output with a "Checked: <epoch>" first line,
# so Morning can tell how old the check is. Writes ONE file. Replaces it only if absent or it starts with "Checked: ".
# Use: bash save-backup-check-v1.sh <backup-freshness script> <Vault backups folder> <output file>
echo "START save-backup-check v1"
fail() { echo "RESULT: FAIL. $1"; echo "END"; exit 1; }
F="$1"; D="$2"; O="$3"
[ -f "$F" ] && [ -d "$D" ] && [ -n "$O" ] || fail "Need: the freshness script, the backups folder, an output file."
[ -d "$O" ] && fail "Output path is a folder."
[ -L "$O" ] && fail "Output path is a link."
[ -e "$O" ] && { head -1 "$O" 2>/dev/null | grep -q '^Checked: [0-9]*$' || fail "Output file exists and is not a saved check. Left alone."; }
T="$O.tmp.$$"
NOW="${MORNING_NOW:-$(date +%s)}"
{ echo "Checked: $NOW"; bash "$F" "$D" 2>/dev/null; } > "$T" 2>/dev/null
if ! tail -1 "$T" | grep -q '^END$'; then rm -f "$T"; fail "The freshness check did not finish. Nothing saved."; fi
mv -f "$T" "$O" 2>/dev/null || { rm -f "$T"; fail "Could not save."; }
echo "Saved: yes"
RW="OTHER"; grep -q '^RESULT: GREEN' "$O" && RW="GREEN"; grep -q '^RESULT: RED' "$O" && RW="RED"
echo "Result word: $RW"
echo "RESULT: OK"; echo "END"
