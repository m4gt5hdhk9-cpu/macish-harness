#!/bin/bash
# copy-mainvault-out-v3.1.sh  (v3.1 = v3 plus ONE change: both git checks run with core.fsmonitor=false and core.hooksPath=/dev/null, so a program named in the vault's own git settings can never be started by the check. v3, 2026-12-13. v2 = v1 plus a "(still working ...)" line about every 3 seconds in every long step
#   (v1 had silences of 7 to 17 s). v3 = v2 plus the review fixes: (1) git check on the ORIGINAL runs before copying and is reported as an
#   original problem; (2) a file name with a line break is reported as such, not as "cloud-only"; (3) it refuses a source folder not named MainVault
#   (so SideVault cannot be copied by mistake; practice runs skip this).
#   v3 is NOT yet re-reviewed by a different thread. NOT run on a real Mac.)
# Purpose: COPY (never move) MainVault out of CloudSync Drive into a new folder in your home folder (normally ~/MainVault),
#          then check the copy. The original is only READ. Nothing is deleted, moved, renamed or edited in the original.
# It makes ONE new folder. It is built in a staging folder named "<name>.copying" and renamed to "<name>" only
# after every check passes. If a check fails, the staging folder is left for you to look at and remove yourself.
# It also makes one private temporary folder under /tmp for its own numbers (one small file) and removes only that at the end.
# Output is counts, byte totals and yes/no lines only: no note names, no paths from inside the vault, no file contents.
# Nothing is uploaded or shared.
#
# How to run (typed, one line):
#   bash <drag this file> <drag MainVault from CloudSync Drive> ~/MainVault
#   Third word (optional): practice  -> a practice run on a folder that is not an Notesapp vault
#     (the destination may then be any new folder inside a subfolder of your home folder, except Documents/Desktop).
# Before: quit Notesapp; Claude app and Claude Code not attached to MainVault; MainVault set to Keep Downloaded (no cloud icons).
#
# HOW TO READ THE RESULT:
#   * The FIRST line must be "START". The LAST two lines must be "RESULT: ..." then "END".
#   * No RESULT line, or the last line is not "END" = FAILED (crash or Control-C). Tell me the last "Step N of 9" line.
#   * "(still working ...)" lines appear every 3 seconds or so during long steps; if none appear for a minute, it is stuck.
# Exit codes: 0 PASS. 1 bad arguments / refused to start. 2 Notesapp running. 3 a check failed (do not use the copy).

echo "START copy-mainvault-out v3 (9 steps)"
export LC_ALL=C
exec 2>/dev/null          # raw tool errors can contain folder or note names; every failure prints fixed words + a number

# ---- sign-of-life helpers (bash 3.2 safe: no process substitution, no EXIT trap) ----
# bgval VAR LABEL CMD [ARGS...]: run CMD in the background, print "(still working ...)" about every 3 s,
# then put CMD's output in VAR (and its exit status in BGST). Only numbers or checksums go through VAR.
GL=$SECONDS      # time of the last sign of life; shared by all jobs so a run of short jobs cannot add up to a long silence
beat() {
  b0=$SECONDS
  while kill -0 "$2" 2>/dev/null; do
    if [ $((SECONDS - GL)) -ge 2 ]; then echo "  (still working: $1, $((SECONDS - b0)) s so far)"; GL=$SECONDS; fi
    sleep 1
  done
}
bgval() {
  bgname="$1"; bglabel="$2"; shift 2
  ( "$@" ) > "$TMP/o" 2>/dev/null &
  bgpid=$!
  beat "$bglabel" "$bgpid"
  wait "$bgpid"; BGST=$?
  eval "$bgname=\"\$(cat \"\$TMP/o\")\""
}
finish() { rm -f "$TMP/o"; rmdir "$TMP"; }
# the long jobs, as small functions so bgval needs no quoting tricks
f_count()   { find "$1" -type f | wc -l | tr -d ' '; }
f_stubs()   { find "$1" -type f -name '*.cloudsync' | wc -l | tr -d ' '; }
f_flags()   { { find "$1" -type f -exec ls -lO {} + 2>/dev/null; echo "@@STATUS $?"; } | awk "$AWKPROG"; }
f_bytes()   { find "$1" -type f -exec ls -l {} + | awk '{s+=$5} END {printf "%.0f", s+0}'; }
f_ditto()   { ditto "$1" "$2" >/dev/null 2>&1; echo $?; }
f_dirs()    { find "$1" -type d | wc -l | tr -d ' '; }
f_links()   { find "$1" -type l | wc -l | tr -d ' '; }
f_names()   { cd "$1" && find . | sort | cksum; }
f_zero()    { find "$1" -type f -size 0 | wc -l | tr -d ' '; }
f_hashes()  { find "$1" -type f -exec shasum -a 256 {} + | awk '{print $1}' | sort | cksum; }
f_diff()    { diff -rq "$1" "$2" >/dev/null 2>&1; echo $?; }
f_readlink(){ find "$1" -type l -exec readlink {} \; | sort | cksum; }
f_fsck()    { GIT_OPTIONAL_LOCKS=0 git -C "$1" -c core.fsmonitor=false -c core.hooksPath=/dev/null fsck --no-progress >/dev/null 2>&1; echo $?; }
f_grep()    { grep -rIlF --exclude-dir=.git -- "$1" "$2" | wc -l | tr -d ' '; }
f_grepdir() { grep -rIlF -- "$1" "$2" | wc -l | tr -d ' '; }
f_newline() { find "$1" -name "*${NL}*" | wc -l | tr -d ' '; }
f_xattr()   { xattr -r "$1" | grep -c 'com.apple.fileprovider'; }
NL="$(printf '\nx')"; NL="${NL%x}"
AWKPROG='
    BEGIN { m = "^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)$"; st = -1 }
    /^@@STATUS / { st = $2; next }
    { for (i = 3; i + 4 <= NF; i++)
        if ($(i+1) ~ /^[0-9]+$/ && $(i+2) ~ m && $(i+3) ~ /^[0-9]+$/ && $(i+4) ~ /^([0-9]+:[0-9]+|[0-9][0-9][0-9][0-9])$/ && $i ~ /^(-|[a-z]+(,[a-z]+)*)$/) {
          c++; if ($i ~ /(^|,)dataless(,|$)/) d++; break } }
    END { printf "%d %d %d", c+0, d+0, st }'

isnum() { case "$1" in ""|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }
stop() { echo "RESULT: STOPPED. $1 Nothing was made."; echo "END"; exit "$2"; }

SRC_IN="$1"; DEST_IN="$2"; MODE="$3"

echo "Step 1 of 9: checking the arguments, Notesapp and the destination"
[ -n "$SRC_IN" ] && [ -n "$DEST_IN" ] || stop "Need two paths: the MainVault folder, then the new folder to make." 1
[ -d "$SRC_IN" ] || stop "First argument is not a folder." 1
case "$MODE" in ""|practice) ;; *) stop "Third word may only be: practice." 1 ;; esac
[ -n "$HOME" ] && [ -d "$HOME" ] || stop "Cannot find your home folder." 1
HOMEP="$(cd "$HOME" 2>/dev/null && pwd -P)" || stop "Cannot open your home folder." 1

SRC="$(cd "$SRC_IN" 2>/dev/null && pwd -P)" || stop "Cannot open the source folder." 1
DEST_TRIM="${DEST_IN%/}"
BASE="${DEST_TRIM##*/}"
case "$BASE" in
  [A-Za-z0-9]*) ;;
  *) stop "New folder name must start with a letter or digit." 1 ;;
esac
case "$BASE" in
  *[!A-Za-z0-9._-]*) stop "New folder name may only use letters, digits, dot, dash, underscore." 1 ;;
esac
case "$DEST_TRIM" in
  */*) PARENT_IN="${DEST_TRIM%/*}"; [ -n "$PARENT_IN" ] || PARENT_IN="/" ;;
  *) PARENT_IN="." ;;
esac
PARENT="$(cd "$PARENT_IN" 2>/dev/null && pwd -P)" || stop "The folder that will hold the new folder does not exist." 1
DEST="$PARENT/$BASE"
STAGE="$PARENT/$BASE.copying"

[ -e "$DEST" ] || [ -L "$DEST" ] && stop "The new folder already exists. This script never reuses or overwrites a folder." 1
[ -e "$STAGE" ] || [ -L "$STAGE" ] && stop "A staging folder (name ending .copying) already exists from an earlier run. Look at it and remove it yourself in Finder." 1

# Destination must be in your home folder, outside every cloud-synced place.
if [ "$MODE" = "practice" ]; then
  case "$PARENT/" in "$HOMEP"/*) ;; *) stop "Practice destination must be inside your home folder." 1 ;; esac
else
  [ "$PARENT" = "$HOMEP" ] || stop "The new folder must be directly inside your home folder (for example ~/MainVault)." 1
fi
case "$PARENT/" in
  "$HOMEP/Documents/"*|"$HOMEP/Desktop/"*) stop "Documents and Desktop can be synced by CloudSync. Choose a place outside them." 1 ;;
  *"/Mobile Documents/"*|*"/CloudStorage/"*|*"/CloudSync Drive/"*) stop "The destination looks like an CloudSync or cloud-synced folder." 1 ;;
esac
# Not inside the source, and the source not inside the destination.
case "$DEST/" in "$SRC"/*) stop "The new folder would be inside the source folder." 1 ;; esac
case "$SRC/" in "$DEST"/*|"$STAGE"/*) stop "The source is inside the new folder's place." 1 ;; esac
# The destination must not be inside any Notesapp vault (walk up looking for .notesapp). Covers the Vaults folder's vaults.
WALK="$PARENT"
while :; do
  [ -d "$WALK/.notesapp" ] && stop "The destination is inside an Notesapp vault." 1
  [ "$WALK" = "/" ] && break
  WALK="${WALK%/*}"; [ -n "$WALK" ] || WALK="/"
done
# The source folder must be named MainVault (so SideVault or another vault cannot be copied by mistake), unless practice.
if [ "$MODE" != "practice" ]; then
  [ "${SRC##*/}" = "MainVault" ] || stop "The first folder is not named MainVault. Drag MainVault, not another vault." 1
fi
# Source must be a vault unless practice.
if [ "$MODE" = "practice" ]; then echo "Practice mode: yes (source not checked for .notesapp)"
else [ -d "$SRC/.notesapp" ] || stop "The source has no .notesapp folder, so it is probably not the MainVault vault." 1; fi
# Source must not be the SideVault-style Sync vault? (cannot know; the plan says drag MainVault only.)

if pgrep -x Notesapp >/dev/null 2>&1; then echo "Notesapp is running: yes"; stop "Quit Notesapp and run again." 2; fi
echo "Notesapp is running: no"
if pgrep -x Claude >/dev/null 2>&1 || pgrep -x claude >/dev/null 2>&1; then echo "Claude app or Claude Code is running: yes. Confirm it is not attached to MainVault."
else echo "Claude app or Claude Code is running: no"; fi
case "$SRC" in *"/Mobile Documents/"*) echo "Source is inside CloudSync Drive: yes" ;; *) echo "Source is inside CloudSync Drive: no" ;; esac

FAIL=0

TMP="$(mktemp -d /tmp/copyout.XXXXXX 2>/dev/null)"
[ -n "$TMP" ] && [ -d "$TMP" ] || stop "Could not make a temporary folder." 1
FAIL=0

echo "Step 2 of 9: checking every file for the cloud-only (dataless) flag and old-style stubs. This can take a minute or more; it is not stuck."
bgval NFILES "counting files" f_count "$SRC"
ls -lO "$SRC" >/dev/null 2>&1; LSST=$?
if [ "$LSST" -eq 0 ]; then
  bgval CHK "reading every file's flags" f_flags "$SRC"
  NCHK="${CHK%% *}"; REST="${CHK#* }"; NDL="${REST%% *}"; FST="${REST##* }"
  isnum "$NFILES" || { echo "Could not count the files: NO"; FAIL=1; NFILES="?"; }
  isnum "$NCHK" || { echo "Could not read the flags check result: NO"; FAIL=1; NCHK="?"; }
  isnum "$NDL" || NDL="?"
  echo "Files whose flags were read and understood: $NCHK of $NFILES"
  echo "Cloud-only files (dataless flag): $NDL"
  [ "$FST" = "0" ] || { echo "Flags check exit status: $FST (0 = fine): NO"; FAIL=1; }
  if [ "$NCHK" = "?" ] || [ "$NFILES" = "?" ] || [ "$NCHK" != "$NFILES" ]; then echo "Dataless check understood every file: NO"; FAIL=1; else echo "Dataless check understood every file: yes"; fi
  [ "$NDL" = "0" ] || FAIL=1
  if [ "$NCHK" != "$NFILES" ]; then
    bgval NLN "looking for line breaks in file names" f_newline "$SRC"
    echo "Files with a line break in their name: $NLN"
    [ "$NLN" != "0" ] && echo "Likely reason the check did not understand every file: file names with a line break. This is NOT a cloud-only problem. Tell me the numbers above."
    NOTUNDERSTOOD=1
  fi
else
  echo "Dataless check could not run (ls -O failed, exit status $LSST): NO"; FAIL=1
fi
bgval PH "looking for old-style stubs" f_stubs "$SRC"
isnum "$PH" || PH="?"
echo "Old-style cloud stubs (.cloudsync): $PH"
[ "$PH" = "0" ] || FAIL=1
if [ "$FAIL" -ne 0 ]; then
  echo "Copy made: not run (a check before copying failed)"
  if [ "$NDL" != "0" ] && [ "$NDL" != "?" ] && [ -n "$NDL" ]; then
    echo "RESULT: FAIL. Nothing was copied. Cloud-only files were found: in Finder, Control-click MainVault > Keep Downloaded, wait for the cloud icons to go, then run again."
  elif [ "$PH" != "0" ]; then
    echo "RESULT: FAIL. Nothing was copied. Old-style cloud stubs (.cloudsync) were found: Keep Downloaded, wait, run again."
  else
    echo "RESULT: FAIL. Nothing was copied. The cloud-only check could not read every file (see the numbers above). Tell me; do not work around it."
  fi
  finish; echo "END"; exit 3
fi

echo "Step 3 of 9: checking free disk space"
bgval SRCBYTES "adding up sizes" f_bytes "$SRC"
AVAILKB="$(df -k "$PARENT" 2>/dev/null | awk 'NR==2 {print $4}')"
if isnum "$SRCBYTES" && isnum "$AVAILKB"; then
  NEEDKB="$(awk -v b="$SRCBYTES" 'BEGIN { printf "%.0f", b/1024*1.2 + 262144 }')"
  echo "Vault size in MB: $((SRCBYTES/1048576))"
  echo "Free space where the copy goes, in MB: $((AVAILKB/1024))"
  if [ "$AVAILKB" -ge "$NEEDKB" ]; then echo "Enough free space (1.2 times the vault plus 256 MB): yes"
  else echo "Enough free space (1.2 times the vault plus 256 MB): NO"; echo "RESULT: STOPPED. Not enough free space. Nothing was made."; finish; echo "END"; exit 1; fi
else
  echo "Could not read the size or free space: NO"; echo "RESULT: STOPPED. Could not check free space. Nothing was made."; finish; echo "END"; exit 1
fi

if [ -d "$SRC/.git" ]; then
  bgval GS "git check on MainVault before copying" f_fsck "$SRC"
  if [ "$GS" = "0" ]; then echo "git check on the ORIGINAL passed: yes"
  else
    echo "git check on the ORIGINAL passed: NO (exit $GS)"
    echo "RESULT: STOPPED. The git history INSIDE MainVault in CloudSync already fails its own check. That is a problem with the original, not with a copy. Nothing was made. Tell me; do not work around it."
    finish; echo "END"; exit 1
  fi
else
  echo "MainVault has no .git folder: nothing to check"
fi

echo "Step 4 of 9: copying into the staging folder. This can take several minutes; it is not stuck."
# ditto copies the folder's contents, keeps modes, times and links, includes hidden folders (.git, .notesapp, .venv).
# (--noextattr was tested on the macOS runner and did NOT drop a fake extended attribute, so it is not used. Step 9 counts CloudSync labels.)
bgval DST "copying" f_ditto "$SRC" "$STAGE"
if [ "$DST" = "0" ] && [ -d "$STAGE" ]; then echo "Copy made: yes"; else echo "Copy made: NO (ditto exit status $DST)"; FAIL=1; fi

if [ "$FAIL" -eq 0 ]; then
  echo "Step 5 of 9: comparing folders, files, links and the full list of names"
  bgval D1 "counting folders in MainVault" f_dirs "$SRC";   bgval F1 "counting files in MainVault" f_count "$SRC";   bgval L1 "counting links in MainVault" f_links "$SRC"
  bgval D2 "counting folders in the copy" f_dirs "$STAGE"; bgval F2 "counting files in the copy" f_count "$STAGE"; bgval L2 "counting links in the copy" f_links "$STAGE"
  SS="$D1 $F1 $L1"; CS="$D2 $F2 $L2"
  echo "Folders / files / links in MainVault: $SS"
  echo "Folders / files / links in the copy: $CS"
  if [ "$SS" = "$CS" ] && isnum "$D1" && isnum "$F1"; then echo "Counts match: yes"; else echo "Counts match: NO"; FAIL=1; fi
  bgval SN "listing names in MainVault" f_names "$SRC"
  bgval CN "listing names in the copy" f_names "$STAGE"
  if [ -n "$SN" ] && [ "$SN" = "$CN" ]; then echo "Name lists identical (one checksum over all names): yes"; else echo "Name lists identical: NO"; FAIL=1; fi
else echo "Step 5 of 9: not run"; fi

if [ "$FAIL" -eq 0 ]; then
  echo "Step 6 of 9: comparing total size and empty files"
  bgval CB "adding up sizes in the copy" f_bytes "$STAGE"
  isnum "$CB" || CB="?"
  echo "Bytes in MainVault: $SRCBYTES"; echo "Bytes in the copy: $CB"
  if [ "$CB" = "$SRCBYTES" ]; then echo "Bytes identical: yes"; else echo "Bytes identical: NO"; FAIL=1; fi
  bgval SZ "counting empty files in MainVault" f_zero "$SRC"; bgval CZ "counting empty files in the copy" f_zero "$STAGE"
  echo "Empty files in MainVault: $SZ"; echo "Empty files in the copy: $CZ"
  if isnum "$SZ" && [ "$SZ" = "$CZ" ]; then echo "Empty-file counts match: yes"; else echo "Empty-file counts match: NO"; FAIL=1; fi
else echo "Step 6 of 9: not run"; fi

if [ "$FAIL" -eq 0 ]; then
  echo "Step 7 of 9: comparing file contents (every file is read once from each side). This can take several minutes; it is not stuck."
  bgval SH1 "reading every file in MainVault" f_hashes "$SRC"
  bgval CH1 "reading every file in the copy" f_hashes "$STAGE"
  if [ -n "$SH1" ] && [ "$SH1" = "$CH1" ]; then echo "All file contents identical (checksum over every file's hash): yes"; else echo "All file contents identical: NO"; FAIL=1; fi
  bgval DIFFST "comparing file by file" f_diff "$SRC" "$STAGE"
  if [ "$DIFFST" = "0" ]; then echo "Second method (file-by-file comparison) agrees: yes"; else echo "Second method (file-by-file comparison) agrees: NO (exit status $DIFFST)"; FAIL=1; fi
  bgval SL "comparing links in MainVault" f_readlink "$SRC"; bgval CL "comparing links in the copy" f_readlink "$STAGE"
  if [ "$SL" = "$CL" ]; then echo "Link targets identical: yes"; else echo "Link targets identical: NO"; FAIL=1; fi
else echo "Step 7 of 9: not run"; fi

echo "Step 8 of 9: checking the git history in the copy (read-only; the original passed the same check before copying)"
if [ -d "$SRC/.git" ]; then
  if [ -d "$STAGE/.git" ]; then
    bgval GC "git check on the copy" f_fsck "$STAGE"
    if [ "$GC" = "0" ]; then echo "git check on the COPY passed: yes"; else echo "git check on the COPY passed: NO (exit $GC)"; FAIL=1; fi
  else echo "git check on the COPY passed: NO (no .git folder in the copy)"; FAIL=1; fi
else
  echo "MainVault has no .git folder: nothing to check"
fi

echo "Step 9 of 9: counting files in the copy that still mention the old CloudSync location (counts only), then renaming"
if [ -d "$STAGE" ]; then
  bgval REFTOT "searching the copy for the old path" f_grep "$SRC" "$STAGE"
  bgval REFCL "searching .claude" f_grepdir "$SRC" "$STAGE/.claude"
  bgval REFVE "searching .venv" f_grepdir "$SRC" "$STAGE/.venv"
  bgval REFIC "searching for the words Mobile Documents" f_grep "Mobile Documents" "$STAGE"
  bgval XA "counting CloudSync sync labels" f_xattr "$STAGE"
  isnum "$XA" || XA="?"
  echo "Text files that contain the old MainVault path: $REFTOT (of these, inside .claude: $REFCL, inside .venv: $REFVE)"
  echo "Text files that contain the words 'Mobile Documents': $REFIC"
  echo "Items in the copy that carry an CloudSync sync label (com.apple.fileprovider...): $XA (information only)"
  echo "Note: these are information, not a pass/fail. A nonzero count in .claude means hooks or settings may still point at the OLD CloudSync copy."
fi

if [ "$FAIL" -eq 0 ]; then
  mv "$STAGE" "$DEST" >/dev/null 2>&1; MVS=$?
  if [ "$MVS" -eq 0 ] && [ -d "$DEST" ] && [ ! -e "$STAGE" ]; then
    echo "Renamed the staging folder to its final name: yes"
    echo "Original MainVault in CloudSync was changed: no (it was only read)"
    echo "Reminder: PASS is not proof the notes open. Do the 3-note test-open on the copy (not in Notesapp) before you rely on it."
    echo "RESULT: PASS. One new folder was made: $BASE"
    finish; echo "END"; exit 0
  fi
  echo "Renamed the staging folder: NO (mv exit status $MVS)"; FAIL=1
fi
echo "RESULT: FAIL. Do not use the copy. The staging folder ($BASE.copying) was left; this script never deletes anything of yours, so remove it yourself in Finder after telling me."
finish; echo "END"; exit 3
