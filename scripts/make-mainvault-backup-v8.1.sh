#!/bin/bash
# make-mainvault-backup-v8.1.sh  (v8.1, written 2026-12-14 from v8.)
# v8.1 changes ONLY this: on a real vault, v8 failed its count check because ditto stored a small "._" companion
# entry (Mac metadata) next to every file that has extended attributes, and the check counted them as files.
# v8.1 makes ditto put that metadata in the zip's __MACOSX folder instead (--sequesterRsrc, the same layout Finder's
# Compress uses), leaves __MACOSX out of the file, size and empty-file comparisons, and prints how many metadata
# entries there were. Everything else is v8 unchanged.
# Purpose: make one dated zip of a folder (normally MainVault) in your "Vault backups" folder, then check it.
# It ONLY creates one new file. It never deletes, moves, overwrites or edits anything.
# It prints counts, byte totals and yes/no lines only: no note names, no paths from inside your vault.
# Nothing is uploaded or saved anywhere except that one zip.
#
# How to run:  bash <drag this file> <drag ~/MainVault> <drag CloudSync Drive/Vault backups> [label]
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
# Exit codes: 0 = every check passed. 1 = bad arguments or refused to start. 2 = Notesapp is running.
#             3 = a check failed (the zip is NOT trustworthy; see the lines printed).

echo "START make-mainvault-backup v8.1 (8 steps)"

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
  echo "RESULT: STOPPED. $1 Nothing was made."
  echo "END"
  exit "$2"
}

SRC_IN="$1"                                  # the folder to zip (normally MainVault)
DEST_IN="$2"                                 # the Vault backups folder
LABEL="${3:-MainVault}"                         # zip name prefix

echo "Step 1 of 8: checking the arguments, Notesapp, and Claude"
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

# Notesapp must be closed. (Process name "Notesapp" is assumed, not verified on your Mac.
# Hand check: with Notesapp open, `pgrep -x Notesapp` in Terminal should print a number.)
if pgrep -x Notesapp >/dev/null 2>&1; then
  echo "Notesapp is running: yes"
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

if [ "$FAIL" -ne 0 ]; then
  echo "Zip made: not run (the cloud-only check failed)"
  echo "RESULT: FAIL. No zip was made. If cloud-only files were found: in Finder, Control-click the folder > Keep Downloaded, wait for the cloud icons to go, then run again. If the check could not run, tell me; do not work around it."
  echo "END"
  exit 3
fi

# Step 4: make the zip. ditto's own messages are hidden because they can contain note names.
echo "Step 4 of 8: making the zip. This can take a minute or more; it is not stuck."
ditto -c -k --sequesterRsrc --keepParent "$SRC" "$OUT" >/dev/null 2>&1
DST=$?
if [ "$DST" -eq 0 ] && [ -f "$OUT" ]; then
  echo "Zip made: yes"
else
  echo "Zip made: NO (ditto exit status $DST)"
  FAIL=1
fi

echo "Step 5 of 8: testing the zip"
if [ "$FAIL" -eq 0 ]; then
  unzip -tq "$OUT" >/dev/null 2>&1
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
  # v8.1: the name is everything after the first 8 fields; entries under __MACOSX/ (Mac metadata) are not counted.
  ZCOUNT="$(unzip -Z "$OUT" 2>/dev/null | awk '/^[-l][-rwxsStT]/ { n = $0; for (k = 0; k < 8; k++) sub(/^[^ ]+ +/, "", n); if (n ~ /^__MACOSX\//) next; c++ } END {print c+0}')"
  ZMETA="$(unzip -Z1 "$OUT" 2>/dev/null | grep '^__MACOSX/' | grep -v '/$' | wc -l | tr -d ' ')"
  # Cross-check with the plain name listing (entries not ending in "/"), skipping __MACOSX entries.
  ZCOUNT2="$(unzip -Z1 "$OUT" 2>/dev/null | grep -v '/$' | grep -v '^__MACOSX/' | wc -l | tr -d ' ')"
  echo "Files in vault: $VCOUNT"
  echo "Files in zip: $ZCOUNT"
  echo "Mac metadata entries in zip (__MACOSX, not counted above): $ZMETA"
  if isnum "$VCOUNT" && isnum "$ZCOUNT" && [ "$VCOUNT" = "$ZCOUNT" ]; then echo "Counts match: yes"; else echo "Counts match: NO"; FAIL=1; fi
  if [ "$ZCOUNT" = "$ZCOUNT2" ]; then echo "Count cross-check (second method) agrees: yes"; else echo "Count cross-check (second method) agrees: NO (second method found $ZCOUNT2)"; FAIL=1; fi

  echo "Step 7 of 8: comparing total size"
  VBYTES="$(find "$SRC" -type f -exec ls -l {} + 2>/dev/null | awk '{s+=$5} END {printf "%.0f", s+0}')"
  # v8.1: sum the sizes of entries outside __MACOSX/ (the listing's name starts after size, date and time).
  ZBYTES="$(unzip -l "$OUT" 2>/dev/null | awk '$1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+-[0-9]+-[0-9]+$/ { n = $0; for (k = 0; k < 3; k++) sub(/^ *[^ ]+ +/, "", n); if (n ~ /^__MACOSX\//) next; s += $1 } END {printf "%.0f", s+0}')"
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
  ZZERO="$(unzip -l "$OUT" 2>/dev/null | awk '$1=="0" && $2 ~ /^[0-9]+-[0-9]+-[0-9]+$/ && $0 !~ /\/$/ && $0 !~ /__MACOSX\// {n++} END {print n+0}')"
  isnum "$VZERO" || VZERO="?"
  isnum "$ZZERO" || ZZERO="?"
  echo "Empty files in vault: $VZERO"
  echo "Empty files in zip: $ZZERO"
  if [ "$VZERO" != "?" ] && [ "$VZERO" = "$ZZERO" ]; then echo "Empty-file counts match: yes"; else echo "Empty-file counts match: NO"; FAIL=1; fi
else
  echo "Steps 6 to 8 (counts, sizes, empty files): not run"
fi

if [ "$FAIL" -eq 0 ]; then
  echo "Reminder: PASS is not proof the notes open. Do the 3-note test-open before you rely on this zip."
  echo "RESULT: PASS. One new file was made: $LABEL-$STAMP.zip"
  echo "END"
  exit 0
fi

if [ -f "$OUT" ]; then
  echo "RESULT: FAIL. Do not trust $LABEL-$STAMP.zip. The script never deletes it; remove it yourself in Finder if you want."
else
  echo "RESULT: FAIL. No zip was made."
fi
echo "END"
exit 3
