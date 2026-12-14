#!/bin/bash
[ "$(id -u)" -ne 0 ] || { echo "run as a normal user: root ignores write bits" >&2; exit 2; }
L="$(cd "$(dirname "$0")" && pwd)/../scripts/lock-digests-v4.1.sh"; T="$(mktemp -d)"; W="$T/w"; pass=0; fail=0
t(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1 (got '$2' want '$3')"; fi; }
mk(){ chmod -R u+w "$T" 2>/dev/null; rm -rf "$W"; mkdir -p "$W/daily" "$W/Out-dir/digests" "$W/Out-dir/weekly"; echo m > "$W/.digest-work-v4"; echo n > "$W/daily/2026-12-01.md"; echo a > "$W/Out-dir/digests/digest-2026-12-01.md"; echo b > "$W/Out-dir/weekly/still-open-2026-12-01.md"; }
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
chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"; echo "lock tests: $pass passed, $fail failed"; [ $fail -eq 0 ]
