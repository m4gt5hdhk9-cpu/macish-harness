#!/bin/bash
# make-mainvault-backup-v9.1.sh  (v9.1 = v9 with one fix: the status file is written only after the name checks; from v8; v8 was independently reviewed READY.)
# v9 = v8 + an optional "--auto" mode for unattended weekly runs (launchd). WITHOUT --auto, v9 behaves as v8 did
# (same checks, same messages, same exit codes, zip made directly under its final name). v9 is NOT yet reviewed by a different thread.
# What --auto adds (all of it is skipped on a hand run):
#   1. Refuses unless the folders are the expected ones: source folder named "MainVault", destination named "Vault backups",
#      label "MainVault" (not a practice label). The v8 vault checks still apply.
#   2. UP-TO-DATE: if the status file records a PASS less than 7 days ago AND that zip is still in the folder, it makes nothing
#      and ends with "RESULT: UP-TO-DATE" (exit 0). So a daily schedule only really backs up about once a week.
#   3. SKIPPED, not stopped, when Notesapp is open: "RESULT: SKIPPED" (exit 4). A hand run still exits 2.
#   4. The zip is made as NAME.zip.partial and renamed to NAME.zip only after every check passed AND Notesapp is still closed.
#      So any NAME.zip made by --auto has passed. A failed one stays as .partial (never deleted). After 3 of them it stops (exit 5).
#   5. Writes ONE small status file in the destination folder, BACKUP-STATUS.txt (dates, a result word, counts; no note names).
#      It overwrites only a file that starts with its own marker line; any other file by that name makes it skip the write.
#   6. Prints retention COUNTS only (zips, zips older than 28 days, partial copies). It deletes nothing, ever.
# Besides the new zip (and its .partial rename) the only thing v9 writes is BACKUP-STATUS.txt, and only in --auto mode.
# Purpose: make one dated zip of a folder (normally MainVault) in your "Vault backups" folder, then check it.
# It ONLY creates one new file. It never deletes, moves, overwrites or edits anything.
# It prints counts, byte totals and yes/no lines only: no note names, no paths from inside your vault.
# Nothing is uploaded or saved anywhere except that one zip.
#
# How to run:  bash <drag this file> <drag ~/MainVault> <drag CloudSync Drive/Vault backups> [label] [--auto]
#   label (optional): a short word for the zip's name; starts with a letter or digit, then letters/digits/dot/dash/underscore.
#   Default "MainVault". Practice runs: a label that starts with "practice" (e.g. practice, practice-test) lets you zip a
#   folder that is NOT an Notesapp vault. Without that label the first folder must contain a ".notesapp" folder.
#   The destination may never be inside any vault (any folder holding ".notesapp"), practice label or not.
# Quit Notesapp first. Make sure Claude (app and Claude Code) is not attached to this folder.
#
# HOW TO READ THE RESULT:
#   * The FIRST line must be "START". The LAST two lines must be "RESULT: ..." then "END".
#   * If the last line is not "END", or there is no RESULT line, the run FAILED (it crashed, was stopped, or
#     Terminal showed an error). Tell me the last "Step N of 8" line you saw; it contains no note names.
#   * PASS means the zip is internally sound and counts, sizes and empty files agree. It does NOT prove the
#     notes inside are readable. The real check is opening 3 notes (plan step 5).
#
# Exit codes: 0 = every check passed (PASS), or --auto found a recent verified zip (UP-TO-DATE).
#             1 = bad arguments or refused to start. 2 = Notesapp is running (hand run).
#             3 = a check failed (the zip is NOT trustworthy; see the lines printed).
#             4 = --auto only: SKIPPED because Notesapp is open (or was opened while the zip was made). Nothing kept.
#             5 = --auto only: 3 failed .partial copies are waiting; stopped until you look at them.

echo "START make-mainvault-backup v9.1 (8 steps)"

# Two fixes from the real-Mac test run:
#  1. Plain byte-by-byte text handling. With the system's UTF-8 locale, grep and awk mis-handled folder names with
#     accents or emoji (extra files counted; awk "multibyte conversion failure"). LC_ALL=C makes them ignore
#     character encoding. It also makes month names English for the dataless check.
export LC_ALL=C
#  2. Hide ALL error text from here on. A raw tool error can contain part of a real folder or note name.
#     Every failure still prints fixed words and a number, then RESULT and END.
exec 2>/dev/null

# isnum VALUE: true only if VALUE is a plain whole number (so a blank or odd result can never pass a comparison).
isnum() {
  case "$1" in
    ""|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

# stop MESSAGE CODE: end early, with a RESULT line and END, before anything was made.
stop() {
  write_status "STOPPED (refused to start, exit $2)"
  echo "RESULT: STOPPED. $1 Nothing was made."
  echo "END"
  exit "$2"
}

# ---- v9: --auto helpers (all do nothing unless AUTO=1 and the destination has passed the v8 checks) ----
AUTO=0
STATUS_OK=0
MARK="MainVault backup status (written by make-mainvault-backup v9.1; safe to read, please do not edit)"
EXPECT_SRC_NAME="MainVault"
EXPECT_DEST_NAME="Vault backups"
# status_field NAME: value of a "NAME: value" line in the existing status file (only if it carries our marker).
status_field() {
  [ -f "$DEST/BACKUP-STATUS.txt" ] || return 0
  [ "$(head -1 "$DEST/BACKUP-STATUS.txt" 2>/dev/null)" = "$MARK" ] || return 0
  grep "^$1: " "$DEST/BACKUP-STATUS.txt" 2>/dev/null | head -1 | sed "s/^$1: //"
}
# count_zips: sets NZIPS, NOLD, NPART (names only matched by pattern; nothing is printed from inside the vault).
count_zips() {
  NZIPS="$(find "$DEST" -maxdepth 1 -type f -name "$LABEL-*.zip" 2>/dev/null | wc -l | tr -d ' ')"
  NOLD="$(find "$DEST" -maxdepth 1 -type f -name "$LABEL-*.zip" -mtime +28 2>/dev/null | wc -l | tr -d ' ')"
  NPART="$(find "$DEST" -maxdepth 1 -type f -name "$LABEL-*.zip.partial" 2>/dev/null | wc -l | tr -d ' ')"
  isnum "$NZIPS" || NZIPS="?"; isnum "$NOLD" || NOLD="?"; isnum "$NPART" || NPART="?"
}
# write_status "RESULT TEXT": rewrites BACKUP-STATUS.txt (auto mode only). Keeps the last PASS lines unless this run passed.
write_status() {
  [ "$AUTO" = 1 ] && [ "$STATUS_OK" = 1 ] || return 0
  local ST="$DEST/BACKUP-STATUS.txt" TMP="$DEST/.BACKUP-STATUS.tmp" NOW LPD LPE LPZ
  if [ -e "$ST" ] && [ "$(head -1 "$ST" 2>/dev/null)" != "$MARK" ]; then
    echo "Status file written: NO (a different file already has that name; left alone)"; return 0
  fi
  NOW="$(date '+%Y-%m-%d %H:%M')"
  LPD="$(status_field "Last PASS date")"; LPE="$(status_field "Last PASS epoch")"; LPZ="$(status_field "Last PASS zip")"
  if [ -n "$PASSNAME" ]; then LPD="$NOW"; LPE="$(date +%s)"; LPZ="$PASSNAME"; fi
  [ -n "$LPD" ] || { LPD="never"; LPE="0"; LPZ="none"; }
  count_zips
  {
    echo "$MARK"
    echo "Last attempt: $NOW"
    echo "Last result: $1"
    echo "Last PASS date: $LPD"
    echo "Last PASS epoch: $LPE"
    echo "Last PASS zip: $LPZ"
    echo "Zips in this folder: $NZIPS; older than 28 days: $NOLD (nothing is deleted; tidy by hand); failed .partial copies: $NPART"
    echo "Red if the last PASS is more than 8 days old at the time you read this."
  } > "$TMP" 2>/dev/null && mv -f "$TMP" "$ST" 2>/dev/null
  if [ $? -eq 0 ]; then echo "Status file written: yes"; else echo "Status file written: NO (could not write it)"; fi
}
PASSNAME=""

# v9: pull out the one option, --auto, wherever it is; the rest are the three positional arguments as in v8.
POS1=""; POS2=""; POS3=""; NPOS=0; BADARG=0
for A in "$@"; do
  case "$A" in
    --auto) AUTO=1 ;;
    --*) BADARG=1 ;;
    *) NPOS=$((NPOS+1)); case "$NPOS" in 1) POS1="$A" ;; 2) POS2="$A" ;; 3) POS3="$A" ;; *) BADARG=1 ;; esac ;;
  esac
done
SRC_IN="$POS1"                               # the folder to zip (normally MainVault)
DEST_IN="$POS2"                              # the Vault backups folder
LABEL="${POS3:-MainVault}"                      # zip name prefix

echo "Step 1 of 8: checking the arguments, Notesapp, and Claude"
[ "$BADARG" = 0 ] || stop "Unknown option or too many arguments (only --auto is allowed)." 1
[ "$AUTO" = 1 ] && echo "Mode: --auto (unattended)" || echo "Mode: hand run"
[ -n "$SRC_IN" ] && [ -n "$DEST_IN" ] || stop "Need two folders: MainVault, then Vault backups." 1
[ -d "$SRC_IN" ]  || stop "First argument is not a folder." 1
[ -d "$DEST_IN" ] || stop "Second argument is not a folder." 1
case "$LABEL" in
  [A-Za-z0-9]*) ;;
  *) stop "Label must start with a letter or digit." 1 ;;
esac
case "$LABEL" in
  *[!A-Za-z0-9._-]*) stop "Label may only use letters, digits, dot, dash, underscore." 1 ;;
esac

SRC="$(cd "$SRC_IN" 2>/dev/null && pwd -P)"   || stop "Cannot open the source folder." 1
DEST="$(cd "$DEST_IN" 2>/dev/null && pwd -P)" || stop "Cannot open the destination folder." 1

# The zip must not be written inside the folder being zipped.
case "$DEST/" in
  "$SRC"/*) stop "Destination is inside the source folder." 1 ;;
esac

# v8 check 1: the destination must not be inside a vault. Walk from the destination up to the top; refuse if the
# destination or any parent holds a ".notesapp" folder. (Catches the folders being dragged in the wrong order.)
# Applies to practice runs too. Prints no names.
WALK="$DEST"
while :; do
  [ -d "$WALK/.notesapp" ] && stop "Destination is inside an Notesapp vault (folders may be in the wrong order: MainVault first, Vault backups second)." 1
  [ "$WALK" = "/" ] && break
  WALK="${WALK%/*}"
  [ -n "$WALK" ] || WALK="/"
done

# v8 check 2: the source must be a vault (hold a ".notesapp" folder), unless the label marks a practice run.
case "$LABEL" in
  practice*) echo "Practice label: yes (the source is not checked for .notesapp)" ;;
  *) [ -d "$SRC/.notesapp" ] || stop "First folder has no .notesapp folder, so it is probably not a vault (wrong order?). For a practice run, add the label practice as the third argument." 1 ;;
esac

# v9.1 (--auto only): the status file may be written only AFTER the destination passed the vault checks AND the three name
# checks below, so a wrongly named destination never gets a file written into it (fix for review finding 1).
if [ "$AUTO" = 1 ]; then
  [ "${SRC##*/}" = "$EXPECT_SRC_NAME" ] || stop "--auto: the source folder is not named $EXPECT_SRC_NAME." 1
  [ "${DEST##*/}" = "$EXPECT_DEST_NAME" ] || stop "--auto: the destination folder is not named $EXPECT_DEST_NAME." 1
  [ "$LABEL" = "MainVault" ] || stop "--auto: the label must be MainVault." 1
  STATUS_OK=1
  # UP-TO-DATE gate: a recorded PASS under 7 days old whose zip is still there.
  GP_E="$(status_field "Last PASS epoch")"; GP_Z="$(status_field "Last PASS zip")"
  NOWE="$(date +%s)"
  if isnum "$GP_E" && isnum "$NOWE" && [ "$GP_E" -gt 0 ] && [ "$NOWE" -ge "$GP_E" ] && [ $((NOWE-GP_E)) -lt 604800 ]; then
    case "$GP_Z" in
      "$LABEL"-[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9].zip)
        if [ -f "$DEST/$GP_Z" ]; then
          echo "A verified zip from the last 7 days exists: yes (age in days: $(( (NOWE-GP_E)/86400 )))"
          count_zips
          echo "Zips in the folder: $NZIPS; older than 28 days: $NOLD (nothing deleted); failed .partial copies: $NPART"
          write_status "UP-TO-DATE (no new zip needed)"
          echo "RESULT: UP-TO-DATE. Nothing was made."
          echo "END"
          exit 0
        fi ;;
    esac
  fi
  echo "A verified zip from the last 7 days exists: no"
fi

# Notesapp must be closed. (Process name "Notesapp" is assumed, not verified on your Mac.
# Hand check: with Notesapp open, `pgrep -x Notesapp` in Terminal should print a number.)
if pgrep -x Notesapp >/dev/null 2>&1; then
  echo "Notesapp is running: yes"
  if [ "$AUTO" = 1 ]; then
    write_status "SKIPPED (Notesapp was open)"
    echo "RESULT: SKIPPED. Notesapp is open, so no backup was made. It will try again at the next scheduled time."
    echo "END"
    exit 4
  fi
  stop "Quit Notesapp and run again." 2
fi
echo "Notesapp is running: no"

if pgrep -x Claude >/dev/null 2>&1 || pgrep -x claude >/dev/null 2>&1; then
  echo "Claude app or Claude Code is running: yes. Confirm it is not attached to this folder."
else
  echo "Claude app or Claude Code is running: no"
fi

case "$SRC" in
  *"/Mobile Documents/"*) echo "Source is inside CloudSync Drive: yes (files may be cloud-only; the dataless check below looks for that)" ;;
  *) echo "Source is inside CloudSync Drive: no" ;;
esac

FAIL=0

# Step 2: cloud-only files BEFORE zipping. Any one means files are not really on this Mac: FAIL.
#    On your Mac, `ls -lO` shows the flag as "dataless" just before the size (a sample line looks like
#    "... staff  compressed,dataless <size> <Month> <day> <year> ..."). Owner or group names can contain spaces, which
#    moves that word, so the check does NOT use a fixed column. For each line it finds the flags word as the word
#    right before "<size> <Month> <day> <time or year>", and counts a line as "understood" only if it finds that pattern.
#    It prints counts only, never the lines.
#    If the check cannot run, exits with an error, or does not understand EVERY file's line, that is a FAIL.
echo "Step 2 of 8: checking every file for the cloud-only (dataless) flag. This can take a minute or more on a big vault; it is not stuck."
NFILES="$(find "$SRC" -type f 2>/dev/null | wc -l | tr -d ' ')"
ls -lO "$SRC" >/dev/null 2>&1
LSST=$?
if [ "$LSST" -eq 0 ]; then
  # The last line the subshell prints is "@@STATUS n" (find's exit status); ls output lines never start with "@".
  CHK="$( { find "$SRC" -type f -exec ls -lO {} + 2>/dev/null; echo "@@STATUS $?"; } | awk '
    BEGIN { m = "^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)$"; st = -1 }
    /^@@STATUS / { st = $2; next }
    { for (i = 3; i + 4 <= NF; i++)
        if ($(i+1) ~ /^[0-9]+$/ && $(i+2) ~ m && $(i+3) ~ /^[0-9]+$/ && $(i+4) ~ /^([0-9]+:[0-9]+|[0-9][0-9][0-9][0-9])$/ && $i ~ /^(-|[a-z]+(,[a-z]+)*)$/) {
          c++; if ($i ~ /(^|,)dataless(,|$)/) d++; break } }
    END { printf "%d %d %d", c+0, d+0, st }')"
  NCHK="${CHK%% *}"; REST="${CHK#* }"; NDL="${REST%% *}"; FST="${REST##* }"
  isnum "$NFILES" || { echo "Could not count the files: NO"; FAIL=1; NFILES="?"; }
  isnum "$NCHK" || { echo "Could not read the flags check result: NO"; FAIL=1; NCHK="?"; }
  isnum "$NDL" || { NDL="?"; }
  echo "Files whose flags were read and understood: $NCHK of $NFILES"
  echo "Cloud-only files (dataless flag): $NDL"
  echo "Flags check exit status: $FST (0 = fine)"
  [ "$FST" = "0" ] || FAIL=1
  if [ "$NCHK" = "?" ] || [ "$NFILES" = "?" ] || [ "$NCHK" != "$NFILES" ]; then echo "Dataless check understood every file: NO"; FAIL=1; else echo "Dataless check understood every file: yes"; fi
  [ "$NDL" = "0" ] || FAIL=1
else
  echo "Dataless check could not run (ls -O failed, exit status $LSST): NO"
  FAIL=1
fi

echo "Step 3 of 8: checking for old-style cloud stubs"
PH="$(find "$SRC" -type f -name '*.cloudsync' 2>/dev/null | wc -l | tr -d ' ')"
isnum "$PH" || PH="?"
echo "Old-style cloud stubs (.cloudsync): $PH"
[ "$PH" = "0" ] || FAIL=1

STAMP="$(date +%Y-%m-%d-%H%M)"               # e.g. 2026-12-17-1930
OUT="$DEST/$LABEL-$STAMP.zip"
[ -e "$OUT" ] && stop "Today's zip name already exists (same minute). Not overwriting." 1
[ "$AUTO" = 1 ] && [ -e "$OUT.partial" ] && stop "A .partial copy with today's name already exists (same minute). Not overwriting." 1
# v9: ZIP is the file actually built and checked. Hand run: the final name (as v8). --auto: NAME.zip.partial, renamed at the end.
ZIP="$OUT"
[ "$AUTO" = 1 ] && ZIP="$OUT.partial"

if [ "$FAIL" -ne 0 ]; then
  echo "Zip made: not run (the cloud-only check failed)"
  write_status "FAIL (cloud-only check failed; no zip made)"
  echo "RESULT: FAIL. No zip was made. If cloud-only files were found: in Finder, Control-click the folder > Keep Downloaded, wait for the cloud icons to go, then run again. If the check could not run, tell me; do not work around it."
  echo "END"
  exit 3
fi

# v9 (--auto only): too many failed .partial copies already waiting means something needs a human; stop before making another.
if [ "$AUTO" = 1 ]; then
  count_zips
  if isnum "$NPART" && [ "$NPART" -ge 3 ]; then
    echo "Failed .partial copies waiting in the folder: $NPART"
    write_status "NEEDS-ATTENTION (3 failed .partial copies waiting)"
    echo "RESULT: NEEDS-ATTENTION. 3 failed .partial copies are waiting; no new zip was made. Look at them (nothing is deleted for you)."
    echo "END"
    exit 5
  fi
  if ! isnum "$NPART"; then
    write_status "STOPPED (could not count partial copies)"
    echo "RESULT: STOPPED. Could not count the .partial copies. Nothing was made."
    echo "END"
    exit 1
  fi
fi

# Step 4: make the zip. ditto's own messages are hidden because they can contain note names.
echo "Step 4 of 8: making the zip. This can take a minute or more; it is not stuck."
ditto -c -k --keepParent "$SRC" "$ZIP" >/dev/null 2>&1
DST=$?
if [ "$DST" -eq 0 ] && [ -f "$ZIP" ]; then
  echo "Zip made: yes"
else
  echo "Zip made: NO (ditto exit status $DST)"
  FAIL=1
fi

echo "Step 5 of 8: testing the zip"
if [ "$FAIL" -eq 0 ]; then
  unzip -tq "$ZIP" >/dev/null 2>&1
  UST=$?
  if [ "$UST" -eq 0 ]; then
    echo "Zip test passed: yes"
  else
    echo "Zip test passed: NO (unzip exit status $UST)"
    FAIL=1
  fi
else
  echo "Zip test passed: not run"
fi

# Steps 6-8: compare file count, total size, and empty-file count (vault vs zip).
#    Folder entries and __MACOSX entries are not counted. Output is numbers and yes/no only.
if [ "$FAIL" -eq 0 ]; then
  echo "Step 6 of 8: comparing file counts"
  VCOUNT="$(find "$SRC" \( -type f -o -type l \) 2>/dev/null | wc -l | tr -d ' ')"
  # Zip file entries, read from the listing's first character: "-" = file, "l" = link, "d" = folder.
  # This does not look at names at all, so accents, emoji and odd bytes cannot change the count.
  ZCOUNT="$(unzip -Z "$ZIP" 2>/dev/null | awk '/^[-l][-rwxsStT]/ {n++} END {print n+0}')"
  # Cross-check with the plain name listing (entries not ending in "/"), skipping __MACOSX entries.
  ZCOUNT2="$(unzip -Z1 "$ZIP" 2>/dev/null | grep -v '/$' | grep -v '^__MACOSX/' | wc -l | tr -d ' ')"
  echo "Files in vault: $VCOUNT"
  echo "Files in zip: $ZCOUNT"
  if isnum "$VCOUNT" && isnum "$ZCOUNT" && [ "$VCOUNT" = "$ZCOUNT" ]; then echo "Counts match: yes"; else echo "Counts match: NO"; FAIL=1; fi
  if [ "$ZCOUNT" = "$ZCOUNT2" ]; then echo "Count cross-check (second method) agrees: yes"; else echo "Count cross-check (second method) agrees: NO (second method found $ZCOUNT2)"; FAIL=1; fi

  echo "Step 7 of 8: comparing total size"
  VBYTES="$(find "$SRC" -type f -exec ls -l {} + 2>/dev/null | awk '{s+=$5} END {printf "%.0f", s+0}')"
  ZBYTES="$(unzip -l "$ZIP" 2>/dev/null | tail -1 | awk '{printf "%.0f", $1+0}')"
  isnum "$VBYTES" || VBYTES="?"
  isnum "$ZBYTES" || ZBYTES="?"
  echo "Bytes in vault: $VBYTES"
  echo "Bytes in zip (uncompressed): $ZBYTES"
  # Allow 1% difference (links and folder entries add a few bytes). A zeroed or missing note shows up here.
  if [ "$VBYTES" != "?" ] && [ "$ZBYTES" != "?" ] && awk -v a="$VBYTES" -v b="$ZBYTES" 'BEGIN { d=a-b; if (d<0) d=-d; lim=a*0.01; if (lim<4096) lim=4096; exit !(d<=lim) }' >/dev/null 2>&1; then
    echo "Sizes match within 1%: yes"
  else
    echo "Sizes match within 1%: NO"; FAIL=1
  fi

  echo "Step 8 of 8: comparing empty files"
  VZERO="$(find "$SRC" -type f -size 0 2>/dev/null | wc -l | tr -d ' ')"
  ZZERO="$(unzip -l "$ZIP" 2>/dev/null | awk '$1=="0" && $2 ~ /^[0-9]+-[0-9]+-[0-9]+$/ && $0 !~ /\/$/ && $0 !~ /__MACOSX\// {n++} END {print n+0}')"
  isnum "$VZERO" || VZERO="?"
  isnum "$ZZERO" || ZZERO="?"
  echo "Empty files in vault: $VZERO"
  echo "Empty files in zip: $ZZERO"
  if [ "$VZERO" != "?" ] && [ "$VZERO" = "$ZZERO" ]; then echo "Empty-file counts match: yes"; else echo "Empty-file counts match: NO"; FAIL=1; fi
else
  echo "Steps 6 to 8 (counts, sizes, empty files): not run"
fi

# v9 (--auto only): Notesapp must STILL be closed, then the checked .partial is renamed to its final name.
if [ "$FAIL" -eq 0 ] && [ "$AUTO" = 1 ]; then
  if pgrep -x Notesapp >/dev/null 2>&1; then
    echo "Notesapp is running: yes (it was opened while the zip was being made)"
    write_status "SKIPPED (Notesapp opened during the run)"
    echo "RESULT: SKIPPED. Notesapp opened during the run, so the copy was not kept as a backup. The .partial file stays; nothing is deleted."
    echo "END"
    exit 4
  fi
  echo "Notesapp is still closed at the end: yes"
  if [ ! -e "$OUT" ] && mv "$ZIP" "$OUT" 2>/dev/null; then
    echo "Renamed .partial to the final name: yes"
  else
    echo "Renamed .partial to the final name: NO"; FAIL=1
  fi
fi

if [ "$FAIL" -eq 0 ]; then
  echo "Reminder: PASS is not proof the notes open. Do the 3-note test-open before you rely on this zip."
  PASSNAME="$LABEL-$STAMP.zip"
  write_status "PASS (new zip made)"
  echo "RESULT: PASS. One new file was made: $LABEL-$STAMP.zip"
  echo "END"
  exit 0
fi

write_status "FAIL (a check failed; see the log)"
if [ -f "$ZIP" ]; then
  echo "RESULT: FAIL. Do not trust ${ZIP##*/}. The script never deletes it; remove it yourself in Finder if you want."
else
  echo "RESULT: FAIL. No zip was made."
fi
echo "END"
exit 3
