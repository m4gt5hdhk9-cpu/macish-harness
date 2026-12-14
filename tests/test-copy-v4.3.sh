#!/bin/bash
# v4.3: snap() now hashes file CONTENTS as well as names and stops loudly on an empty snapshot; the happy-path runs snapshot the vault argument; mutants prove the checks catch a content-only change.
# v4.2: hash tool is shasum -a 256 on a Mac, sha256sum elsewhere; with neither, stop loudly. n0 has wc padding stripped (Mac wc pads with spaces).
if command -v shasum >/dev/null 2>&1; then HT="shasum -a 256"; elif command -v sha256sum >/dev/null 2>&1; then HT="sha256sum"; else echo "STOPPED: no sha256 tool (shasum or sha256sum)"; exit 2; fi
[ "$(printf a | $HT | cut -c1-8)" = ca978112 ] || { echo "STOPPED: the hash tool does not give the known hash of the letter a"; exit 2; }
# test-copy-v4.sh: FAKE-data tests for copy-daily-notes-v4.1.sh in a temp dir. Linux bash only so far.
C0="$(cd "$(dirname "$0")" && pwd)/../scripts/copy-daily-notes-v4.1.sh"; P="${FAKE_DAILY:?set FAKE_DAILY to a folder of fake yyyy-mm-dd.md notes}"
T="$(mktemp -d)"; mkdir -p "$T/vdummy"; C=cpv; cpv(){ if [ $# -ge 4 ]; then shift; bash "$C0" "$@"; else shift; bash "$C0" "$@" "$T/vdummy"; fi; }  # tests that give no vault get an unrelated empty one
 S="$T/src"; W="$T/work"; mkdir -p "$S" "$T/priv"; echo SECRETCANARY > "$T/priv/s.md"
cp -p "$P"/*.md "$S/"; n0=$(ls "$S" | wc -l | tr -d ' ')
echo x > "$S/notes.txt"; echo x > "$S/2026-12-14.md.bak"; echo x > "$S/2026-1-1.md"; mkdir "$S/2026-12-20.md"; ln -s "$T/priv/s.md" "$S/2026-12-21.md"; ln -s "$T/priv" "$S/2026-12-22.md"
pass=0; fail=0; snap(){ local r; r="$( (cd "$1" 2>/dev/null && { find . | sort; find . -type f | sort | while IFS= read -r f; do $HT < "$f"; printf '%s\n' "$f"; done; }) | $HT)"; if [ -z "$r" ] || [ ! -d "$1" ]; then echo "SNAP-FAILED-$RANDOM$RANDOM"; else echo "$r"; fi; }
t(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1 (got '$2' want '$3')"; fi; }
before="$(snap "$S")"
vd0="$(snap "$T/vdummy")"; out="$(cpv x "$S" "$W")"; rc=$?; t "vault argument untouched by the happy-path run" "$(snap "$T/vdummy")" "$vd0"
t "exit 0" $rc 0; t "copied count" "$(ls "$W/daily" | wc -l | tr -d ' ')" "$n0"; t "summary says copied N" "$(echo "$out" | grep -c "copied: $n0 ")" 1; t "start line printed" "$(echo "$out" | grep -c "^start: ")" 1; t "marker made" "$([ -f "$W/.digest-work-v4" ] && echo y)" y
t "no symlink copied" "$(find "$W" -type l | wc -l | tr -d ' ')" 0; t "canary not in work" "$(grep -rl SECRETCANARY "$W" | wc -l | tr -d ' ')" 0
t "no junk names copied" "$(ls "$W/daily" | grep -vc '^[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}\.md$')" 0
t "copies read-only" "$(find "$W/daily" -type f -perm -u+w | wc -l | tr -d ' ')" 0
t "Out-dir folders made" "$(ls -d "$W/Out-dir/digests" "$W/Out-dir/weekly" 2>/dev/null | wc -l | tr -d ' ')" 2
t "output has no file names" "$(echo "$out" | grep -c '20[0-9][0-9]-')" 0
after="$(snap "$S")"; t "source untouched" "$before" "$after"
out="$(cpv x "$S" "$W")"; t "second run ok (read-only copies replaced)" $? 0
rm -f "$S/2030-01-07.md"; out="$(cpv x "$S" "$W")"; t "stale copy counted" "$(echo "$out" | grep -c 'stale copies in work folder: 1')" 1
cpv x "$S" "$S/inside" >/dev/null 2>&1; t "work inside source refused" $? 2
cpv x "$T/nope" "$W" >/dev/null 2>&1; t "missing source refused" $? 2
cpv x "$S" "relative" >/dev/null 2>&1; t "relative work refused" $? 2
ln -s "$T/priv" "$T/linksrc"; cpv x "$T/linksrc" "$T/w2" >/dev/null 2>&1; t "symlinked source refused" $? 2
mkdir -p "$T/w3/daily"; rmdir "$T/w3/daily"; ln -s "$T/priv" "$T/w3/daily"; cpv x "$S" "$T/w3" >/dev/null 2>&1; t "symlinked work/daily refused" $? 2
# ---- v4: (never write into the source/vault; refuse before creating anything)
S2="$T/src2"; mkdir -p "$S2"; cp -p "$P"/*.md "$S2/"; b="$(snap "$S2")"
cpv x "$S2/" "$S2/work" >/dev/null 2>&1; t "1a trailing slash source, work inside: refused" $? 2; t "1a source untouched" "$(snap "$S2")" "$b"
cpv x "$S2//" "$S2//work/" >/dev/null 2>&1; t "1a double slashes: refused" $? 2; t "1a source untouched (//)" "$(snap "$S2")" "$b"
( cd "$T" && cpv x "src2" "$S2/work" >/dev/null 2>&1 ); t "1b relative source, work inside: refused" $? 2; t "1b source untouched" "$(snap "$S2")" "$b"
( cd "$T" && cpv x "src2/../src2" "$T/src2/x/y" >/dev/null 2>&1 ); t "1b dotdot source, deep work inside: refused" $? 2; t "1b source untouched (deep)" "$(snap "$S2")" "$b"
cpv x "$S2" "$T" >/dev/null 2>&1; t "work folder CONTAINS the source: refused" $? 2
mkdir -p "$T/vaultx/daily"; cp -p "$P"/*.md "$T/vaultx/daily/"; vb="$(snap "$T/vaultx")"
cpv x "$T/vaultx/daily" "$T/vaultx/Work-dir" "$T/vaultx" >/dev/null 2>&1; t "work inside vault: refused" $? 2; t "vault untouched" "$(snap "$T/vaultx")" "$vb"
ln -s "$T/vaultx" "$T/vlink"; cpv x "$S2" "$T/vlink/inner" "$T/vaultx" >/dev/null 2>&1; t "work path through a symlink into the vault: refused" $? 2; t "vault untouched (symlink path)" "$(snap "$T/vaultx")" "$vb"
# 1c work folder is a symlink into the vault; or Out-dir is: refuse BEFORE any mkdir
ln -s "$T/vaultx" "$T/wlink"; cpv x "$S2" "$T/wlink" >/dev/null 2>&1; t "1c work folder is a symlink: refused" $? 2; t "1c vault untouched" "$(snap "$T/vaultx")" "$vb"
mkdir -p "$T/w4"; echo x > "$T/w4/.digest-work-v4"; ln -s "$T/vaultx" "$T/w4/Out-dir"; cpv x "$S2" "$T/w4" >/dev/null 2>&1; t "1c Out-dir is a symlink: refused" $? 2; t "1c vault untouched (Out-dir link)" "$(snap "$T/vaultx")" "$vb"; t "1c nothing made in w4 except the link and marker" "$(ls -A "$T/w4" | wc -l | tr -d ' ')" 2
mkdir -p "$T/w5/Out-dir"; ln -s "$T/vaultx" "$T/w5/daily"; echo x > "$T/w5/.digest-work-v4"; cpv x "$S2" "$T/w5" >/dev/null 2>&1; t "1c daily is a symlink: refused" $? 2; t "1c vault untouched (daily link)" "$(snap "$T/vaultx")" "$vb"
mkdir -p "$T/w6"; echo keep > "$T/w6/precious.txt"; cpv x "$S2" "$T/w6" >/dev/null 2>&1; t "non-empty folder without marker refused" $? 2; t "precious file kept" "$(cat "$T/w6/precious.txt")" keep
dd="$T/dangling"; ln -s "$T/nowhere" "$dd"; cpv x "$S2" "$dd/x" >/dev/null 2>&1; t "dangling symlink in path refused" $? 2
echo a > "$T/f.txt"; cpv x "$S2" "$T/f.txt/x" >/dev/null 2>&1; t "path through a file refused" $? 2
cpv x "$S2" "/" >/dev/null 2>&1; t "work = / refused" $? 2
cpv x "$S2" "$T/w7/../w8" >/dev/null 2>&1; t "dotdot in work path refused" $? 2
cpv x "$S2" "$T/ok1/" >/dev/null 2>&1; t "trailing slash work folder is fine" $? 0; t "vault argument untouched (ok1 run)" "$(snap "$T/vdummy")" "$vd0"; t "ok1 holds notes" "$(ls "$T/ok1/daily" | wc -l | tr -d ' ')" "$n0"
# ---- v4.1 vault root REQUIRED; case-insensitive overlap
bash "$C0" "$S2" "$T/nv1" >/dev/null 2>&1; t "no vault argument: refused" $? 2; t "no vault argument: nothing created" "$([ -e "$T/nv1" ] && echo made || echo no)" no
bash "$C0" "$S2" "$T/nv2" "" >/dev/null 2>&1; t "empty vault argument: refused" $? 2
bash "$C0" "$S2" "$T/nv3" "$T/nope" >/dev/null 2>&1; t "missing vault dir: refused" $? 2; t "missing vault: nothing created" "$([ -e "$T/nv3" ] && echo made || echo no)" no
bash "$C0" "$S2" "$T/VAULTX/Work-dir" "$T/vaultx" >/dev/null 2>&1; t "work typed in other case inside vault: refused" $? 2
bash "$C0" "$S2" "$T/Src2/work" "$T/vdummy" >/dev/null 2>&1; t "work inside source typed in other case: refused" $? 2; t "source untouched (case)" "$(snap "$S2")" "$b"
bash "$C0" "$S2" "$T/okv/w" "$T/vdummy" >/dev/null 2>&1; t "explicit vault, safe work folder: ok" $? 0
# progress lines at scale
mkdir -p "$T/big"; i=0; while [ $i -lt 1200 ]; do i=$((i+1)); d=$(printf '%04d' $((2000 + i / 366)))-$(printf '%02d' $(( (i % 12) + 1 )))-$(printf '%02d' $(( (i % 28) + 1 ))); echo "n$i" > "$T/big/$d-$i.md"; done
for k in 1 2 3; do echo c > "$T/big/2030-01-0$k.md"; done
outb="$(cpv x "$T/big" "$T/bigw" 2>&1)"; t "progress lines every 500" "$(echo "$outb" | grep -c '^progress: ')" 2; t "scale run: only 3 plain notes copied" "$(echo "$outb" | grep -c 'copied: 3 ')" 1
# ---- v4.3 mutation checks: prove snap() and the untouched-checks would CATCH damage
sm="$T/snapmut"; mkdir -p "$sm"; printf 'aaaa\n' > "$sm/n.md"; m0="$(snap "$sm")"
printf 'bbbb\n' > "$sm/n.md"; t "snap detects a content-only change (same name, same size)" "$([ "$(snap "$sm")" != "$m0" ] && echo caught || echo MISSED)" caught
printf 'aaaa\n' > "$sm/n.md"; t "snap returns to the same value when content is restored" "$(snap "$sm")" "$m0"
touch "$sm/new.md"; t "snap detects a new file" "$([ "$(snap "$sm")" != "$m0" ] && echo caught || echo MISSED)" caught
t "snap of a missing folder cannot match itself" "$([ "$(snap "$T/nope")" != "$(snap "$T/nope")" ] && echo loud || echo SILENT)" loud
# mutant scripts: a copy of the real script with ONE harmful line added; the same untouched-checks must flag them
mk_mut(){ cp "$C0" "$T/mut.sh"; printf '%s\n' "$1" >> "$T/mut.sh"; }
mk_mut 'echo changed >> "$SC/2030-01-07.md"'
S3="$T/src3"; mkdir -p "$S3"; cp -p "$P"/*.md "$S3/"; b3="$(snap "$S3")"; mkdir -p "$T/v3d"; bash "$T/mut.sh" "$S3" "$T/mw1" "$T/v3d" >/dev/null 2>&1
t "mutant that edits a source note's content is caught" "$([ "$(snap "$S3")" != "$b3" ] && echo caught || echo MISSED)" caught
mk_mut 'echo stray > "$VC/stray.md"'
v3b="$(snap "$T/v3d")"; bash "$T/mut.sh" "$S3" "$T/mw2" "$T/v3d" >/dev/null 2>&1
t "mutant that writes into the vault argument is caught" "$([ "$(snap "$T/v3d")" != "$v3b" ] && echo caught || echo MISSED)" caught
rm -rf "$T"; echo "copy tests: $pass passed, $fail failed"; [ $fail -eq 0 ]
