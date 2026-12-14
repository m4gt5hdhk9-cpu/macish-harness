#!/bin/bash
# backup-freshness-v1.sh  (written 2026-12-13; NOT yet reviewed; NOT tested on a real Mac). READ-ONLY.
# Reads BACKUP-STATUS.txt in Vault backups and says GREEN or RED. Writes nothing. Prints dates, counts, yes/no only.
# GREEN = last verified backup is 8 days old or less. RED = older, never, or the status file is missing/unreadable.
# How to run:  bash <drag this file> <drag Vault backups>
# Exit codes: 0 GREEN, 1 RED or cannot tell. Last two lines: "RESULT: ..." then "END".
echo "START backup-freshness v1 (read-only)"
export LC_ALL=C
exec 2>/dev/null
D="$1"; [ -d "$D" ] || { echo "RESULT: RED. First argument is not a folder."; echo "END"; exit 1; }
ST="$D/BACKUP-STATUS.txt"
MARK="MainVault backup status (written by make-mainvault-backup v9.1; safe to read, please do not edit)"
[ -f "$ST" ] || { echo "Status file present: no"; echo "RESULT: RED. No status file (the job may never have run)."; echo "END"; exit 1; }
[ "$(head -1 "$ST")" = "$MARK" ] || { echo "RESULT: RED. The status file is not the expected one."; echo "END"; exit 1; }
E="$(grep '^Last PASS epoch: ' "$ST" | head -1 | sed 's/^Last PASS epoch: //')"
NOW="$(date +%s)"
case "$E" in ""|*[!0-9]*) echo "RESULT: RED. Cannot read the last PASS time."; echo "END"; exit 1 ;; esac
echo "Last attempt: $(grep '^Last attempt: ' "$ST" | head -1 | sed 's/^Last attempt: //')"
echo "Last result: $(grep '^Last result: ' "$ST" | head -1 | sed 's/^Last result: //')"
echo "Last PASS date: $(grep '^Last PASS date: ' "$ST" | head -1 | sed 's/^Last PASS date: //')"
[ "$E" -gt 0 ] || { echo "RESULT: RED. No backup has passed yet."; echo "END"; exit 1; }
[ "$NOW" -ge "$E" ] || { echo "RESULT: RED. The last PASS time is in the future (clock problem)."; echo "END"; exit 1; }
AGE=$(( (NOW-E)/86400 ))
echo "Days since the last verified backup: $AGE"
echo "Job loaded: $(launchctl print "gui/$(id -u)/com.local.mainvault-backup" >/dev/null 2>&1 && echo yes || echo no)"
grep '^Zips in this folder' "$ST" | head -1
if [ "$AGE" -le 8 ]; then echo "RESULT: GREEN. Last verified backup is $AGE day(s) old."; echo "END"; exit 0; fi
echo "RESULT: RED. Last verified backup is $AGE days old (limit 8)."; echo "END"; exit 1
