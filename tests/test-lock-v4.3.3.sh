#!/bin/bash
[ "$(id -u)" -ne 0 ] || { echo "run as a normal user: root ignores write bits" >&2; exit 2; }
L="$(cd "$(dirname "$0")" && pwd)/../scripts/lock-digests-v4.3.1.sh"; T="$(mktemp -d)"; W="$T/w"; pass=0; fail=0
t(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1 (got '$2' want '$3')"; fi; }
clearflags(){ command -v chflags >/dev/null 2>&1 && chflags -R nouchg "$T" 2>/dev/null; return 0; }   # v4.3.2: on a Mac a test can leave REAL uchg flags; clear them before any rm/chmod

# v4.3.3: interrupt cleanup. Minimal on purpose: a plain function, signals only (INT TERM HUP), NO EXIT trap (bash 3.2: an EXIT trap plus a crash can hang).
# It clears real immutable flags, makes the tree writable, removes the temp folder and exits 130. No process substitution, no subshell, no kill inside.
on_signal() { echo "interrupted: cleaning up $T"; clearflags; chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"; exit 130; }
trap on_signal INT TERM HUP
echo "temp folder: $T   (if this test is ever cut off and the folder is left behind, run: chflags -R nouchg \"$T\"  then delete it)"
flagged(){ if [ -n "${SHIMSTATE:-}" ]; then grep -c -x -F "$1" "$SHIMSTATE" 2>/dev/null; else ls -ldO "$1" 2>/dev/null | grep -c uchg; fi; }   # 1 if flagged
mkshim(){ ES="$1"; ST="$2"; mkdir -p "$ES"; : > "$ST"
cat > "$ES/chflags" <<SH
#!/bin/sh
ST="$ST"; rec=no; mode=""
for a in "\$@"; do
  case "\$a" in -R) rec=yes ;; uchg|nouchg) mode="\$a" ;; *)
    if [ "\$mode" = uchg ]; then echo "\$a" >> "\$ST"
    elif [ "\$mode" = nouchg ]; then
      if [ "\$rec" = yes ]; then grep -v -F -e "\$a/" -e "\$a" "\$ST" > "\$ST.n"; else grep -v -x -F -e "\$a" "\$ST" > "\$ST.n"; fi; mv "\$ST.n" "\$ST"; : 
    fi ;;
  esac
done
exit 0
SH
cat > "$ES/chmod" <<SH
#!/bin/sh
ST="$ST"; first=yes
for a in "\$@"; do
  if [ "\$first" = yes ]; then first=no; continue; fi
  if grep -x -F -q -e "\$a" "\$ST" 2>/dev/null; then echo "chmod: \$a: Operation not permitted" >&2; exit 1; fi
done
exec /bin/chmod "\$@"
SH
chmod +x "$ES/chflags" "$ES/chmod"
}
if [ -n "${MACSIM:-}" ]; then mkshim "$T/macsim" "$T/macstate"; PATH="$T/macsim:$PATH"; export PATH; SHIMSTATE="$T/macstate"; export SHIMSTATE; fi   # MACSIM=1 pretends this machine has chflags (Linux check of the Mac branch)
mk(){ clearflags; chmod -R u+w "$T" 2>/dev/null; rm -rf "$W"; mkdir -p "$W/daily" "$W/Out-dir/digests" "$W/Out-dir/weekly"; echo m > "$W/.digest-work-v4"; echo n > "$W/daily/2026-12-01.md"; echo a > "$W/Out-dir/digests/digest-2026-12-01.md"; echo b > "$W/Out-dir/weekly/still-open-2026-12-01.md"; }
macpath_checks(){ # $1 = real | shim. Real: uses the PATH as is. Shim: caller sets PATH and SHIMSTATE. Checks the flags REALLY get set (run), moved (lock) and cleared (unlock).
  local tag="$1"
  mk; bash "$L" run "$W" >/dev/null 2>&1
  t "[$tag] run: daily copy is flagged" "$(flagged "$W/daily/2026-12-01.md")" 1
  t "[$tag] run: earlier digest is flagged" "$(flagged "$W/Out-dir/digests/digest-2026-12-01.md")" 1
  t "[$tag] run: earlier weekly note is flagged" "$(flagged "$W/Out-dir/weekly/still-open-2026-12-01.md")" 1
  t "[$tag] run: digests FOLDER is not flagged" "$(flagged "$W/Out-dir/digests")" 0
  t "[$tag] run: a new digest can still be created" "$(can "$W/Out-dir/digests/digest-2026-12-02.md")" y
  bash "$L" lock "$W" >/dev/null 2>&1; t "[$tag] lock after run exit 0" $? 0
  t "[$tag] lock: digests FOLDER is flagged" "$(flagged "$W/Out-dir/digests")" 1
  t "[$tag] lock: weekly FOLDER is flagged" "$(flagged "$W/Out-dir/weekly")" 1
  bash "$L" unlock "$W" >/dev/null 2>&1; t "[$tag] unlock exit 0" $? 0
  t "[$tag] unlock: daily copy no longer flagged" "$(flagged "$W/daily/2026-12-01.md")" 0
  t "[$tag] unlock: digests folder no longer flagged" "$(flagged "$W/Out-dir/digests")" 0
}
can(){ ( : > "$1" ) 2>/dev/null && { rm -f "$1"; echo y; } || echo n; }
canmk(){ mkdir "$1" 2>/dev/null && { rmdir "$1"; echo y; } || echo n; }
mk
out="$(bash "$L" run "$W")"; t "run exit" $? 0; t "run: no new file in work root" "$(can "$W/stray.md")" n; t "run: no new folder in work root" "$(canmk "$W/newdir")" n
t "run: no new file in Out-dir" "$(can "$W/Out-dir/stray.md")" n; t "run: no new file in daily" "$(can "$W/daily/x.md")" n
t "run: marker not overwritable" "$( ( echo z > "$W/.digest-work-v4" ) 2>/dev/null && echo y || echo n)" n
t "run: digests writable" "$(can "$W/Out-dir/digests/digest-2026-12-02.md")" y; t "run: weekly writable" "$(can "$W/Out-dir/weekly/s.md")" y
t "run: no names in output" "$(echo "$out" | grep -c '20[0-9][0-9]-')" 0
bash "$L" lock "$W" >/dev/null; t "lock exit" $? 0; t "lock: digests folder closed" "$(can "$W/Out-dir/digests/digest-2026-12-02.md")" n; t "lock: weekly closed" "$(can "$W/Out-dir/weekly/s.md")" n
t "lock: existing digest file read-only" "$([ -w "$W/Out-dir/digests/digest-2026-12-01.md" ] && echo w || echo ro)" ro
bash "$L" unlock "$W" >/dev/null; t "unlock exit" $? 0; t "unlock: work root writable" "$(can "$W/stray.md")" y; t "unlock: daily writable" "$(can "$W/daily/x.md")" y; t "unlock: Out-dir writable" "$(can "$W/Out-dir/s.md")" y
bash "$L" run "$W" >/dev/null; bash "$L" run "$W" >/dev/null; t "run twice ok" $? 0; bash "$L" lock "$W" >/dev/null; bash "$L" lock "$W" >/dev/null; t "lock twice ok" $? 0; bash "$L" unlock "$W" >/dev/null
mkdir "$W/.claude"; bash "$L" run "$W" >/dev/null; t "run: .claude folder closed" "$(can "$W/.claude/settings.json")" n; bash "$L" unlock "$W" >/dev/null; t "unlock reopens .claude" "$(can "$W/.claude/settings.json")" y
bash "$L" frob "$W" >/dev/null 2>&1; t "bad mode" $? 2; bash "$L" run rel >/dev/null 2>&1; t "relative refused" $? 2
mkdir -p "$T/nm"; bash "$L" run "$T/nm" >/dev/null 2>&1; t "no marker refused" $? 2
ln -s "$W" "$T/lw"; bash "$L" run "$T/lw" >/dev/null 2>&1; t "symlinked work refused" $? 2
mv "$W/Out-dir/weekly" "$T/wk"; ln -s "$T/wk" "$W/Out-dir/weekly"; bash "$L" run "$W" >/dev/null 2>&1; t "symlinked weekly refused" $? 2

# ---- v4.2: in-place edits of EXISTING files (real-Mac finding) and the chflags calls (shim; real uchg semantics are Mac-only)
mk; bash "$L" run "$W" >/dev/null
t "run: in-place append to a daily copy fails" "$( ( echo more >> "$W/daily/2026-12-01.md" ) 2>/dev/null && echo y || echo n)" n
t "run: in-place append to an earlier digest fails" "$( ( echo more >> "$W/Out-dir/digests/digest-2026-12-01.md" ) 2>/dev/null && echo y || echo n)" n
t "run: in-place append to an earlier weekly note fails" "$( ( echo more >> "$W/Out-dir/weekly/still-open-2026-12-01.md" ) 2>/dev/null && echo y || echo n)" n
bash "$L" lock "$W" >/dev/null
t "lock: in-place append to a digest fails" "$( ( echo more >> "$W/Out-dir/digests/digest-2026-12-01.md" ) 2>/dev/null && echo y || echo n)" n
t "lock: in-place append to the marker fails" "$( ( echo more >> "$W/.digest-work-v4" ) 2>/dev/null && echo y || echo n)" n
bash "$L" unlock "$W" >/dev/null
t "unlock reopens folders only: the daily copy file stays read-only (copy script does its own chmod u+w)" "$( ( echo more >> "$W/daily/2026-12-01.md" ) 2>/dev/null && echo y || echo n)" n
t "unlock reopens folders only: an old digest file stays read-only" "$( ( echo more >> "$W/Out-dir/digests/digest-2026-12-01.md" ) 2>/dev/null && echo y || echo n)" n
# chflags shim: logs every call and applies nothing
SH="$T/shim"; mkdir -p "$SH"; printf '#!/bin/sh\necho "$@" >> "%s/chflags.log"\nexit 0\n' "$T" > "$SH/chflags"; chmod +x "$SH/chflags"
mk; : > "$T/chflags.log"; PATH="$SH:$PATH" bash "$L" unlock "$W" >/dev/null; t "unlock calls chflags -R nouchg first" "$(head -1 "$T/chflags.log" | grep -c '^-R nouchg ')" 1
: > "$T/chflags.log"; out="$(PATH="$SH:$PATH" bash "$L" run "$W")"; t "run flags the daily copy" "$(grep -c '^uchg .*daily/2026-12-01.md' "$T/chflags.log")" 1
t "run flags the earlier digest" "$(grep -c '^uchg .*digests/digest-2026-12-01.md' "$T/chflags.log")" 1
t "run flags the earlier weekly note" "$(grep -c '^uchg .*weekly/still-open-2026-12-01.md' "$T/chflags.log")" 1
t "run does NOT flag the digests folder (new digests must still be written)" "$(grep -c '^uchg [^ ]*Out-dir/digests$' "$T/chflags.log")" 0
t "run reports the flag count" "$(echo "$out" | grep -c 'immutable flags set: [1-9]')" 1
: > "$T/chflags.log"; PATH="$SH:$PATH" bash "$L" lock "$W" >/dev/null; t "lock flags the digests folder" "$(grep -c '^uchg [^ ]*Out-dir/digests$' "$T/chflags.log")" 1
printf '#!/bin/sh\nexit 1\n' > "$SH/chflags"; PATH="$SH:$PATH" bash "$L" run "$W" >/dev/null 2>&1; t "a failing chflags stops the script (exit 2)" $? 2
if command -v chflags >/dev/null 2>&1; then
  # v4.3.2 Mac path: the REAL chflags is present, so the script must say it set flags, and they must really be set/cleared
  mk; out="$(bash "$L" run "$W")"; t "Mac path: run says flags were set (not 'mode bits only')" "$(echo "$out" | grep -c 'immutable flags set: [1-9]')" 1; t "Mac path: no 'mode bits only' text" "$(echo "$out" | grep -c 'mode bits only')" 0
  macpath_checks real
  bash "$L" unlock "$W" >/dev/null; t "Mac path: unlock leaves no real flags in the tree" "$(ls -lORa "$W" 2>/dev/null | grep -c uchg)" 0
else
  mk; out="$(bash "$L" run "$W")"; t "no chflags (Linux): says mode bits only" "$(echo "$out" | grep -c 'mode bits only')" 1
fi
clearflags; 

# ---- v4.3 ENFORCING shim: chflags keeps a state file; chmod FAILS on a flagged path, like a real immutable flag
mkshim "$T/eshim" "$T/flagstate"
EP="$ES:$PATH"; nflag(){ grep -c . "$ST" | tr -d ' '; }
mk; : > "$ST"
PATH="$EP" bash "$L" run "$W" >/dev/null 2>&1; t "enforcing shim: run exit 0" $? 0; t "enforcing shim: run flagged files" "$([ "$(nflag)" -ge 3 ] && echo y || echo n)" y
PATH="$EP" bash "$L" lock "$W" >/dev/null 2>&1; t "enforcing shim: lock AFTER run exit 0 (the v4.2 bug)" $? 0
t "enforcing shim: digests folder flagged after lock" "$(grep -c -x -F "$W/Out-dir/digests" "$ST")" 1
PATH="$EP" bash "$L" lock "$W" >/dev/null 2>&1; t "enforcing shim: lock twice" $? 0
PATH="$EP" bash "$L" run "$W" >/dev/null 2>&1; t "enforcing shim: run AFTER lock without unlock" $? 0
PATH="$EP" bash "$L" run "$W" >/dev/null 2>&1; t "enforcing shim: run twice" $? 0
t "enforcing shim: digests folder NOT flagged in run (new digest can be made)" "$(grep -c -x -F "$W/Out-dir/digests" "$ST")" 0
PATH="$EP" bash "$L" unlock "$W" >/dev/null 2>&1; t "enforcing shim: unlock exit 0" $? 0; t "enforcing shim: unlock leaves no flags" "$(nflag)" 0
PATH="$EP" bash "$L" unlock "$W" >/dev/null 2>&1; t "enforcing shim: unlock twice" $? 0
SHIMSTATE="$ST"; export SHIMSTATE; : > "$ST"; OLDP="$PATH"; PATH="$EP"; macpath_checks shim; PATH="$OLDP"; unset SHIMSTATE
# the shim reproduces the v4.2 bug (proves the shim can fail)
if [ -f "$(dirname "$L")/lock-digests-v4.2.sh" ]; then L2="$(dirname "$L")/lock-digests-v4.2.sh"; mk; : > "$ST"; PATH="$EP" bash "$L2" run "$W" >/dev/null 2>&1; PATH="$EP" bash "$L2" lock "$W" >/dev/null 2>&1; t "enforcing shim reproduces the v4.2 bug: v4.2 lock after run FAILS" $? 2; PATH="$EP" bash "$L" unlock "$W" >/dev/null 2>&1; fi
# if chflags -R nouchg itself fails: unlock stops and prints the manual fix
printf '#!/bin/sh\nexit 1\n' > "$ES/chflags"; chmod +x "$ES/chflags"; mk
msg="$(PATH="$EP" bash "$L" unlock "$W" 2>&1 >/dev/null)"; rc=$?; t "failing chflags -R nouchg: unlock exits 2" $rc 2; t "failing chflags -R nouchg: message names the manual command" "$(echo "$msg" | grep -c 'chflags -R nouchg')" 1
clearflags; chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"; echo "lock tests: $pass passed, $fail failed"; [ $fail -eq 0 ]
