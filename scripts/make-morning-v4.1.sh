#!/bin/bash
# make-morning-v4.1.sh  (2026-12-13; v4 + cap is one running count per section name; NOT yet re-reviewed; FAKE data only; no Mac run)
# Builds <Claude-out>/Morning.md from the newest valid digest + a saved backup result made by save-backup-check-v1.sh.
# Copy rule (allowlist): only list lines under the known sections Tasks, Ideas, Info, Glimmers, Also captured, and numbered
# lines under "Today: top 3", are copied. Everything else (any other heading, fences, text, journal) is dropped and only counted.
# Writes ONE file: Morning.md (replaced only if absent or marked made-by: claude). Never edits any other file.
# Stdout: fixed-shape lines only (words, counts, dates). Never note text. On any FAIL the old Morning.md is left untouched.
# Use: bash make-morning-v4.1.sh <Claude-out folder> [<saved backup result file>]
# Test hooks (tests only): MORNING_TODAY=YYYY-MM-DD, MORNING_NOW=<epoch seconds>.
echo "START make-morning v4.1"
export LC_ALL=C
fail() { echo "RESULT: FAIL. $1"; echo "END"; exit 1; }
OUT="$1"; BK="$2"
[ -n "$OUT" ] && [ -d "$OUT/digests" ] || fail "No digests folder in the first argument."
M="$OUT/Morning.md"
[ -d "$M" ] && fail "Morning.md is a folder. Left alone."
[ -L "$M" ] && fail "Morning.md is a link. Left alone."
if [ -e "$M" ]; then
  head -8 "$M" 2>/dev/null | grep -q '^made-by: claude$' || fail "Morning.md exists and is not marked made-by: claude. Left alone."
fi
rm -f "$OUT"/.Morning.tmp.* 2>/dev/null

TODAY="${MORNING_TODAY:-$(date +%Y-%m-%d)}"
NOW="${MORNING_NOW:-$(date +%s)}"
daynum() {
  local y m d; y=$((10#${1%%-*})); m=${1#*-}; d=$((10#${m#*-})); m=$((10#${m%%-*}))
  if [ $m -le 2 ]; then y=$((y-1)); m=$((m+12)); fi
  echo $(( 365*y + y/4 - y/100 + y/400 + (153*(m-3)+2)/5 + d ))
}
case "$TODAY" in [0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]) ;; *) fail "Cannot read today's date." ;; esac
case "$NOW" in ""|*[!0-9]*) fail "Cannot read the clock." ;; esac
TN=$(daynum "$TODAY")


# One awk program, three modes (top / body / count). Allowlist copy; a fence or any non-list line ends a section.
AWKPROG='
function bump() { if (started) other++ }
function isblank(x) { return x ~ /^[ \t]*$/ }
function islist(x)  { return x ~ /^[ \t]*[-*][ \t]/ }
BEGIN { infm=0; fence=0; kind=""; t=0 }
{
  line=$0; sub(/\r$/,"",line)
  if (NR==1 && line ~ /^---[ \t]*$/) { infm=1; next }
  if (infm) { if (line ~ /^(---|\.\.\.)[ \t]*$/) infm=0; next }
  if (line ~ /^ ? ? ?(```|~~~)/) { fence=!fence; kind=""; bump(); next }
  if (fence) { if (!isblank(line)) bump(); next }
  if (line ~ /^## /) {
    started=1
    name=tolower(substr(line,4)); gsub(/[ \t#]+$/,"",name); kind=""
    if (name=="today: top 3") { kind="top"; seentop=1 }
    else if (name ~ /^(tasks|ideas|info|glimmers|also captured)$/) { kind="sec"; capnow=(name=="tasks")?200:15
      if (mode=="body") { print ""; print "### " substr(line,4) } }
    else if (name ~ /journal/) kind="jr"
    next
  }
  if (isblank(line)) { next }
  if (kind=="top")      { if (line ~ /^[0-9]+\. / && t<3) { if (mode=="top") print line; t++ } else { kind=""; bump() } next }
  if (kind=="sec")      { if (islist(line)) { if (cnt[name]<capnow) { if (mode=="body") print line; cnt[name]++ } else more++ } else { kind=""; bump() } next }
  if (kind=="jr")       { if (islist(line)) jn++; else { kind=""; bump() } next }
  bump()
}
END { if (mode=="count") print more+0, jn+0, other+0, seentop+0 }'

# Item A: newest valid digest with shell builtins only (no process per file)
BEST=""; BESTD=""
for f in "$OUT"/digests/digest-????-??-??.md; do
  [ -f "$f" ] && [ ! -L "$f" ] && [ -r "$f" ] || continue
  b="${f##*/}"; dd="${b#digest-}"; dd="${dd%.md}"
  case "$dd" in [0-9][0-9][0-9][0-9]-0[1-9]-[0-3][0-9]|[0-9][0-9][0-9][0-9]-1[0-2]-[0-3][0-9]) ;; *) continue ;; esac
  case "${dd#*-*-}" in 0[1-9]|[12][0-9]|3[01]) ;; *) continue ;; esac
  [ "$dd" \> "$TODAY" ] && continue
  if [ -z "$BESTD" ] || [ "$dd" \> "$BESTD" ]; then BESTD="$dd"; BEST="$f"; fi
done
[ -n "$BEST" ] || fail "No usable digest file found (none readable, or all dated in the future)."
DN="digest-$BESTD"
AGE=$(( TN - $(daynum "$BESTD") ))
CNT="$(awk -v mode=count "$AWKPROG" "$BEST" 2>/dev/null)"
set -- $CNT; MORE="${1:-0}"; JN="${2:-0}"; OTHER="${3:-0}"; SEENTOP="${4:-0}"
[ "$SEENTOP" = "1" ] || fail "Newest digest has no 'Today: top 3' section. Morning.md not changed."

# Item D: backup age comes from the "Checked: <epoch>" first line written by save-backup-check-v1.sh
B="UNKNOWN"; BTXT="Backup state unknown: no saved result was given, or it is unreadable."; BAGE=""
if [ -n "$BK" ] && [ -f "$BK" ] && [ ! -L "$BK" ]; then
  C="$(head -1 "$BK" 2>/dev/null | sed -n 's/^Checked: \([0-9]\{1,11\}\)$/\1/p')"
  if [ -z "$C" ]; then
    BTXT="Backup state unknown: the saved result has no check time. Save it with save-backup-check-v1.sh."
  elif C=$((10#$C)); [ "$C" -gt $((NOW+300)) ]; then
    BTXT="Backup state unknown: the saved check time is in the future (clock problem)."
  elif [ $((NOW-C)) -gt 129600 ]; then
    BTXT="Backup state unknown: the saved check is more than 36 hours old. Run the check again."
  else
    R="$(grep '^RESULT: ' "$BK" 2>/dev/null | tail -1)"
    N="$(printf '%s' "$R" | sed -n 's/^RESULT: [A-Z]*\..* \([0-9][0-9]*\) day.*$/\1/p')"
    case "$N" in ""|*[!0-9]*) BAGE="" ;; *) BAGE="$N" ;; esac
    case "$R" in
      "RESULT: GREEN"|"RESULT: GREEN."*) B="GREEN"; BTXT="Last verified backup passed${BAGE:+, $BAGE day(s) old}." ;;
      "RESULT: RED"|"RESULT: RED."*)     B="RED";   BTXT="The backup needs attention${BAGE:+; last verified backup is $BAGE day(s) old}." ;;
    esac
  fi
fi
case "$B" in GREEN) ICON="🟢";; RED) ICON="🔴";; *) ICON="⚪";; esac

# Items B,C: allowlist copy (see AWKPROG). Counts come from a separate pass, so no marker lines can be forged or dropped.
TMP="$OUT/.Morning.tmp.$$"
TOPTXT="$(awk -v mode=top "$AWKPROG" "$BEST" 2>/dev/null)"
BODY="$(awk -v mode=body "$AWKPROG" "$BEST" 2>/dev/null)"
{
  echo "---"; echo "type: morning"; echo "made-by: claude"; echo "backup: $B"
  echo "built: $(date '+%Y-%m-%d %H:%M')"; echo "digest: \"[[$DN]]\""; echo "---"
  echo "# Good morning"; echo
  echo "Built $(date '+%Y-%m-%d %H:%M') from [[$DN]]."
  if [ $AGE -gt 2 ]; then echo; echo "> [!warning] This digest is $AGE days old. Today's captures have not been digested yet."; fi
  echo; echo "## Backup: $ICON $B"; echo "$BTXT"
  [ "$B" = "RED" ] && echo "*Smallest step: run the backup steps when you have 5 minutes.*"
  [ "$B" = "UNKNOWN" ] && echo "*Smallest step: run save-backup-check-v1.sh (see README).*"
  echo
  echo "## Today: top 3"; printf '%s\n' "$TOPTXT"
  echo
  echo "## Yesterday's captures, sorted"
  printf '%s\n' "$BODY"
  [ "$((MORE+OTHER))" -gt 0 ] && { echo; echo "*About $((MORE+OTHER)) more lines are in the full digest (over the cap, or in other sections).*"; }
  if [ "${JN:-0}" -gt 0 ]; then echo; if [ "$JN" -eq 1 ]; then echo "*Journal: 1 entry, kept in the digest only.*"; else echo "*Journal: $JN entries, kept in the digest only.*"; fi; fi
  echo; echo "---"
  echo "Full digest: [[$DN]]. Made by Claude; tick boxes in the digest, not here."
} > "$TMP" 2>/dev/null
if ! tail -1 "$TMP" 2>/dev/null | grep -q '^Full digest: '; then rm -f "$TMP"; fail "Could not write a complete Morning.md. Old one not changed."; fi
mv -f "$TMP" "$M" 2>/dev/null || { rm -f "$TMP"; fail "Could not replace Morning.md."; }
T3=$(grep -c '^[1-3]\. ' "$M")
echo "Backup state: $B"
echo "Digest date: $BESTD ($AGE day(s) old)"
echo "Top-3 lines: $T3"
[ "$T3" -eq 0 ] && echo "WARNING: the digest's top 3 is empty."
[ $AGE -gt 2 ] && echo "WARNING: the digest is stale."
echo "Lines in Morning.md: $(wc -l < "$M" | tr -d ' ')"
echo "RESULT: OK"; echo "END"
