#!/bin/bash
# check-backup-zip-v1.sh  (v1, 2026-12-14) READ-ONLY check of one backup zip against its vault.
# It reads the folder and the zip. It never writes, moves, deletes, unzips to disk or uploads anything.
# It prints counts and yes/no lines only: no note names, no paths from inside the vault.
# How to run:  bash <drag this file> <drag the MainVault folder> <drag the zip>
# Question it answers: are the zip's extra entries only Mac metadata companions ("._" files),
# and does the zip hold one entry for every file and shortcut in the vault?
echo "START check-backup-zip v1 (4 steps)"
export LC_ALL=C
exec 2>/dev/null
isnum() { case "$1" in ""|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }
stop() { echo "RESULT: STOPPED. $1"; echo "END"; exit "$2"; }

SRC_IN="$1"; ZIP="$2"
[ -n "$SRC_IN" ] && [ -n "$ZIP" ] || stop "Need two things: the vault folder, then the zip." 1
[ -d "$SRC_IN" ] || stop "First argument is not a folder." 1
[ -f "$ZIP" ] || stop "Second argument is not a file." 1
case "$ZIP" in *.zip) ;; *) stop "Second argument is not a .zip file." 1 ;; esac
SRC="$(cd "$SRC_IN" && pwd -P)" || stop "Cannot open the folder." 1

echo "Step 1 of 4: counting the vault (this can take a minute; it is not stuck)"
find "$SRC" -maxdepth 0 -xattr >/dev/null || stop "This Mac's find cannot test extended attributes." 3
VF="$(find "$SRC" -type f | wc -l | tr -d ' ')"
VL="$(find "$SRC" -type l | wc -l | tr -d ' ')"
VLD="$(find "$SRC" -type l -exec test -d {} \; -print | wc -l | tr -d ' ')"
VDU="$(find "$SRC" -type f -name '._*' | wc -l | tr -d ' ')"
VXF="$(find "$SRC" -type f -xattr | wc -l | tr -d ' ')"
VXD="$(find "$SRC" -type d -xattr | wc -l | tr -d ' ')"
VXL="$(find "$SRC" -type l -xattr | wc -l | tr -d ' ')"
VHL="$(find "$SRC" -type f -links +1 | wc -l | tr -d ' ')"
echo "Vault files: $VF"
echo "Vault shortcuts (symlinks): $VL (of these, pointing to folders: $VLD)"
echo "Vault files whose name starts with ._ : $VDU"
echo "Vault files with extra Mac info (extended attributes): $VXF"
echo "Vault folders with extra Mac info: $VXD"
echo "Vault shortcuts with extra Mac info: $VXL"
echo "Vault files with more than one hard link: $VHL"

echo "Step 2 of 4: reading the zip's table of contents (names are counted, never shown)"
# unzip -Z lines: first char "-" file, "l" link, "d" folder. The name is everything after the first 8 fields
# (it may contain spaces); only its last part is looked at.
ZC="$(unzip -Z "$ZIP" | awk '
  /^[-l][-rwxsStT]/ {
    t = substr($0, 1, 1); n = $0; for (k = 0; k < 8; k++) sub(/^[^ ]+ +/, "", n); m = n; sub(/.*\//, "", m)
    if (n ~ /^__MACOSX\//) { mac++; next }
    if (t == "l") lk++
    if (m ~ /^\._/) du++; else other++
  }
  END { printf "%d %d %d %d", other+0, du+0, lk+0, mac+0 }')"
set -- $ZC
ZO="$1"; ZDU="$2"; ZL="$3"; ZMAC="$4"
for v in "$VF" "$VL" "$VDU" "$VXF" "$VXD" "$VXL" "$ZO" "$ZDU" "$ZL" "$ZMAC"; do isnum "$v" || stop "A count could not be read (a tool failed)." 3; done
echo "Zip entries that are ordinary files or shortcuts (not ._): $ZO"
echo "Zip entries whose name starts with ._ : $ZDU"
echo "Zip shortcut entries: $ZL"
echo "Zip entries in __MACOSX: $ZMAC"

echo "Step 3 of 4: matching"
# Companion entries hold Mac metadata. ditto writes one per file, folder or shortcut that has extended attributes:
# either as a "._" entry next to it (plain ditto -c -k, as in backup v8) or under __MACOSX/ (--sequesterRsrc, v8.1).
# Real "._" files that are in the vault itself are ordinary files, so they are subtracted first.
EXPCOMP=$((VXF + VXD + VXL))
COMP=$((ZDU - VDU + ZMAC))
VALL=$((VF + VL))
ZREAL=$((ZO + VDU))
OK=1
if [ "$ZREAL" = "$VALL" ]; then echo "Zip entries for vault files and shortcuts equal the vault's count: yes ($ZREAL)"; else echo "Zip entries for vault files and shortcuts equal the vault's count: NO (zip $ZREAL, vault $VALL)"; OK=0; fi
if [ "$ZL" = "$VL" ]; then echo "Shortcut counts match: yes"; else echo "Shortcut counts match: NO (zip $ZL, vault $VL)"; OK=0; fi
if [ "$COMP" = "$EXPCOMP" ]; then echo "Metadata companion entries equal items with extra Mac info: yes ($COMP)"; else echo "Metadata companion entries equal items with extra Mac info: NO (zip $COMP, expected $EXPCOMP)"; OK=0; fi

echo "Step 4 of 4: zip self-test"
unzip -tq "$ZIP" >/dev/null; UST=$?
if [ "$UST" -eq 0 ]; then echo "Zip test passed: yes"; else echo "Zip test passed: NO (exit $UST)"; OK=0; fi

if [ "$OK" -eq 1 ]; then
  echo "RESULT: EXPLAINED. The zip's counts match the vault's as it is now, and the extra entries are only Mac metadata. Counts only: this does not compare names."
else
  echo "RESULT: NOT EXPLAINED. Send me these lines; do not rely on this zip yet."
fi
echo "END"
