#!/bin/bash
# run-zip-fix-v1.sh : FAKE DATA ONLY. Tests backup v8.1 (metadata kept in __MACOSX, not counted) and the read-only
# zip check v1 on a fake vault at real scale: 3,200 folders, about 8,000 files, 3,600 with extended attributes,
# 13 shortcuts, 28 empty files, dot-folders, odd names. Also negative tests and a restore round trip.
[ "$(uname)" = Darwin ] || { echo "STOPPED: Mac only"; exit 2; }
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "STOPPED: GitHub runner only (it deletes folders it made)"; exit 2; }
export LC_ALL=C PATH=/usr/bin:/bin:/usr/sbin:/sbin
HERE=$(cd "$(dirname "$0")" && pwd); SD=$(cd "$HERE/../scripts" && pwd -P)
W=$(cd "$(mktemp -d /tmp/zf.XXXXXX)" && pwd -P)
[ -n "$W" ] && { case "$W" in /tmp/zf.*|/private/tmp/zf.*) ;; *) false;; esac; } || { echo STOPPED; exit 2; }
PASSN=0; FAILN=0
ok() { if [ "$1" = yes ]; then PASSN=$((PASSN+1)); echo "TEST PASS: $2"; else FAILN=$((FAILN+1)); echo "TEST FAIL: $2"; fi; }
has() { grep -qF "$2" "$1" && echo yes || echo no; }

echo "##CASE build"
V="$W/src/Vault"; mkdir -p "$V/.notesapp/plugins" "$V/.git/objects/ab" "$V/.trash"
echo '{}' > "$V/.notesapp/app.json"; echo x > "$V/.git/objects/ab/cdef"; echo ref > "$V/.git/HEAD"; echo t > "$V/.trash/zzname-old.md"; printf d > "$V/.DS_Store"
i=0
while [ $i -lt 3200 ]; do d="$V/area$((i % 40))/zzname-dir$i"; mkdir -p "$d"; printf 'note %s\n' $i > "$d/a.md"; printf 'more %s\n' $i > "$d/b.md"; [ $((i % 2)) -eq 0 ] && printf 'third\n' > "$d/c.md"; i=$((i+1)); done
i=0; while [ $i -lt 28 ]; do : > "$V/area1/zzname-dir$((i*40+1))/empty.md"; i=$((i+1)); done
i=0; while [ $i -lt 12 ]; do ln -s a.md "$V/area2/zzname-dir$((i*40+2))/link.md"; i=$((i+1)); done
ln -s area3 "$V/link-to-folder"
printf 'x\n' > "$V/area4/caf$(printf '\303\251') zzname.md"; printf 'x\n' > "$V/area4/emoji$(printf '\360\237\215\216')zzname.md"
printf 'x\n' > "$V/area5/._zzname-real.md"
n=0; for f in $(find "$V" -type f \( -name 'a.md' -o -name 'b.md' \) | head -3600); do xattr -w com.example.tag yes "$f"; n=$((n+1)); done
xattr -w com.apple.quarantine "0081;00000000;Probe;" "$V/area6/zzname-dir6/b.md"
xattr -w com.example.tag yes "$V/area7"
echo "files $(find "$V" -type f | wc -l | tr -d ' ')  links $(find "$V" -type l | wc -l | tr -d ' ')  folders $(find "$V" -type d | wc -l | tr -d ' ')  xattr files $(find "$V" -type f -xattr | wc -l | tr -d ' ')"
echo CASE-COMPLETE

run() {  # run SCRIPT LABEL OUTFILE
  mkdir -p "$W/dst-$2"; S=$(date +%s)
  /bin/bash "$SD/$1" "$V" "$W/dst-$2" "$2" > "$3" 2>&1; echo "exit $?" >> "$3"
  echo "seconds $(( $(date +%s) - S ))"; cat "$3"
}
echo "##CASE v8 (expected FAIL: the old count check)"
run make-mainvault-backup-v8.sh practice-old "$W/o8.txt"
ok "$(has "$W/o8.txt" 'Counts match: NO')" "v8 reproduces the count mismatch"
Z8=$(ls "$W/dst-practice-old"/*.zip | head -1)
echo CASE-COMPLETE

echo "##CASE v8.1 (expected PASS)"
run make-mainvault-backup-v8.1.sh practice-new "$W/o81.txt"
ok "$(has "$W/o81.txt" 'RESULT: PASS')" "v8.1 passes on the same vault"
ok "$(has "$W/o81.txt" 'exit 0')" "v8.1 exit 0"
ok "$( [ "$(head -1 "$W/o81.txt")" = "START make-mainvault-backup v8.1 (8 steps)" ] && echo yes || echo no)" "first line START"
ok "$( [ "$(tail -2 "$W/o81.txt" | head -1)" = "END" ] && echo yes || echo no)" "END before exit line"
Z81=$(ls "$W/dst-practice-new"/*.zip | head -1)
echo CASE-COMPLETE

echo "##CASE check on v8 zip (expected EXPLAINED)"
/bin/bash "$SD/check-backup-zip-v1.sh" "$V" "$Z8" > "$W/c8.txt" 2>&1; echo "exit $?" >> "$W/c8.txt"; cat "$W/c8.txt"
ok "$(has "$W/c8.txt" 'RESULT: EXPLAINED')" "check explains the v8 zip"
echo CASE-COMPLETE
echo "##CASE check on v8.1 zip (expected EXPLAINED)"
/bin/bash "$SD/check-backup-zip-v1.sh" "$V" "$Z81" > "$W/c81.txt" 2>&1; echo "exit $?" >> "$W/c81.txt"; cat "$W/c81.txt"
ok "$(has "$W/c81.txt" 'RESULT: EXPLAINED')" "check explains the v8.1 zip"
echo CASE-COMPLETE

echo "##CASE negatives"
cp "$Z8" "$W/miss.zip"; E=$(unzip -Z1 "$W/miss.zip" | grep 'zzname-dir9/b.md$' | head -1); zip -qd "$W/miss.zip" "$E"
/bin/bash "$SD/check-backup-zip-v1.sh" "$V" "$W/miss.zip" > "$W/n1.txt" 2>&1; cat "$W/n1.txt" | grep -E 'NO|RESULT'
ok "$(has "$W/n1.txt" 'RESULT: NOT EXPLAINED')" "check catches one missing note"
cp "$Z8" "$W/extra.zip"; mkdir -p "$W/ex/Vault"; echo e > "$W/ex/Vault/zzname-extra.md"; (cd "$W/ex" && zip -q "$W/extra.zip" Vault/zzname-extra.md)
/bin/bash "$SD/check-backup-zip-v1.sh" "$V" "$W/extra.zip" > "$W/n2.txt" 2>&1; grep -E 'NO|RESULT' "$W/n2.txt"
ok "$(has "$W/n2.txt" 'RESULT: NOT EXPLAINED')" "check catches one extra non-metadata entry"
cp "$Z8" "$W/nometa.zip"; E=$(unzip -Z1 "$W/nometa.zip" | grep '/\._' | grep -v '_zzname-real' | head -1); zip -qd "$W/nometa.zip" "$E"
/bin/bash "$SD/check-backup-zip-v1.sh" "$V" "$W/nometa.zip" > "$W/n3.txt" 2>&1; grep -E 'NO|RESULT' "$W/n3.txt"
ok "$(has "$W/n3.txt" 'RESULT: NOT EXPLAINED')" "check catches one missing metadata companion"
/bin/bash "$SD/check-backup-zip-v1.sh" "$V" "$W/nothere.zip" > "$W/n4.txt" 2>&1; cat "$W/n4.txt"
ok "$(has "$W/n4.txt" 'RESULT: STOPPED')" "check stops on a missing zip"
# v8.1 must still FAIL when a real note is missing from its OWN zip: a stand-in ditto runs the real one, then removes one note entry.
mkdir -p "$W/shim" "$W/dst-drop"
printf '%s\n' '#!/bin/bash' '/usr/bin/ditto "$@" || exit $?' 'for a in "$@"; do OUT="$a"; done' 'E=$(unzip -Z1 "$OUT" | grep "zzname-dir9/b.md$" | head -1)' '[ -n "$E" ] && zip -qd "$OUT" "$E"' > "$W/shim/ditto"; chmod +x "$W/shim/ditto"
PATH="$W/shim:$PATH" /bin/bash "$SD/make-mainvault-backup-v8.1.sh" "$V" "$W/dst-drop" practice-drop > "$W/n5.txt" 2>&1; echo "exit $?" >> "$W/n5.txt"; grep -E 'NO|RESULT|exit' "$W/n5.txt"
ok "$(has "$W/n5.txt" 'Counts match: NO')" "v8.1 catches one note missing from its own zip (count)"
ok "$(has "$W/n5.txt" 'exit 3')" "v8.1 exits 3 when a note is missing from its own zip"
echo CASE-COMPLETE

echo "##CASE restore round trips"
mkdir -p "$W/r1" "$W/r2"; ditto -x -k "$Z81" "$W/r1"; (cd "$W/r2" && unzip -q "$Z81")
ok "$(diff -r "$V" "$W/r1/Vault" >/dev/null && echo yes || echo no)" "ditto restore of v8.1 zip: contents identical"
ok "$( [ "$(find "$W/r1/Vault" -type f -xattr | wc -l | tr -d ' ')" = "$(find "$V" -type f -xattr | wc -l | tr -d ' ')" ] && echo yes || echo no)" "ditto restore of v8.1 zip: extended attributes back on the same number of files"
ok "$( [ "$(find "$W/r1" -name '._*' | wc -l | tr -d ' ')" = 1 ] && echo yes || echo no)" "ditto restore: only the vault's own ._ file present"
ok "$(diff -r "$V" "$W/r2/Vault" >/dev/null && echo yes || echo no)" "plain unzip restore of v8.1 zip: contents identical (metadata left aside in __MACOSX)"
mkdir -p "$W/r3"; ditto -x -k "$Z8" "$W/r3"
ok "$(diff -r "$V" "$W/r3/Vault" >/dev/null && echo yes || echo no)" "ditto restore of the OLD v8 zip: contents identical (so a v8 zip is usable)"
echo CASE-COMPLETE

echo "##CASE privacy"
ok "$(cat "$W"/o8.txt "$W"/o81.txt "$W"/c8.txt "$W"/c81.txt "$W"/n1.txt "$W"/n2.txt "$W"/n3.txt "$W"/n4.txt "$W"/n5.txt | grep -c zzname | sed 's/^0$/yes/')" "no fake note or folder name appears in any script output"
echo CASE-COMPLETE
echo "TOTAL: $PASSN passed, $FAILN failed"
chmod -R u+w "$W" 2>/dev/null; rm -rf "$W"
[ "$FAILN" -eq 0 ]
