#!/bin/bash
# test-lock-interrupt-v4.3.3.sh: starts test-lock-v4.3.3.sh, interrupts it at several moments with TERM, HUP and (via python3, because a background bash job ignores INT) INT,
# and checks: exit status 130, its temp folder is gone, and no immutable flag is left behind. FAKE data. Normal user only.
# On a Mac this exercises the REAL chflags cleanup; on Linux the same checks run without flags (the folder removal and exit status still count).
[ "$(id -u)" -ne 0 ] || { echo "run as a normal user" >&2; exit 2; }
H="$(cd "$(dirname "$0")" && pwd)"; SUT="${SUT:-$H/test-lock-v4.3.3.sh}"; BASHBIN="${BASHBIN:-bash}"
pass=0; fail=0; t(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1 (got '$2' want '$3')"; fi; }
OUT="$(mktemp -d)"
run_case() { # name signal delay
  local name="$1" sig="$2" delay="$3" log="$OUT/$name.log" pid tmp n rc
  if [ "$sig" = INT ]; then
    command -v python3 >/dev/null 2>&1 || { echo "SKIPPED $name: no python3 (a background bash job ignores INT)"; return; }
    python3 -c '
import subprocess, sys, time, signal
p = subprocess.Popen([sys.argv[1], sys.argv[2]], stdout=open(sys.argv[3], "w"), stderr=subprocess.STDOUT)
time.sleep(float(sys.argv[4])); p.send_signal(signal.SIGINT); rc = p.wait(); sys.exit(rc if rc >= 0 else 128 - rc)' "$BASHBIN" "$SUT" "$log" "$delay"
    rc=$?
  else
    "$BASHBIN" "$SUT" > "$log" 2>&1 &
    pid=$!
    sleep "$delay"; kill -"$sig" "$pid" 2>/dev/null
    wait "$pid"; rc=$?
  fi
  tmp="$(sed -n 's/^temp folder: \([^ ]*\) .*/\1/p' "$log" | head -1)"
  t "$name: the test printed its temp folder" "$([ -n "$tmp" ] && echo y || echo n)" y
  if [ $rc -eq 0 ]; then echo "note $name: finished before the signal arrived (delay too long); not counted as a cleanup check"; return; fi
  t "$name: exit status 130" $rc 130
  t "$name: temp folder removed" "$([ -n "$tmp" ] && [ -e "$tmp" ] && echo left || echo gone)" gone
  if [ -n "$tmp" ] && [ -e "$tmp" ]; then t "$name: no flags left" "$(ls -lORa "$tmp" 2>/dev/null | grep -c uchg)" 0; command -v chflags >/dev/null 2>&1 && chflags -R nouchg "$tmp" 2>/dev/null; chmod -R u+w "$tmp" 2>/dev/null; rm -rf "$tmp"; fi
  t "$name: cleanup message printed" "$(grep -c '^interrupted: cleaning up' "$log")" 1
}
t "the test has no EXIT trap" "$(grep -c "^trap .* EXIT\|^trap .* 0\b" "$SUT")" 0
for d in 0.2 0.6 1.2; do run_case "TERM-$d" TERM "$d"; run_case "HUP-$d" HUP "$d"; run_case "INT-$d" INT "$d"; done
rm -rf "$OUT"; echo "interrupt tests: $pass passed, $fail failed"; [ $fail -eq 0 ]
