#!/bin/bash
# switchover-test-v2.sh: checks for switchover-check-v2.sh on FAKE data. Usage: bash switchover-test-v2.sh SCRIPT [bulk]. It treats $HOME as a scratch home folder and DELETES things in it (Library, .claude, .zshrc ...), so run it only with HOME pointed at an empty fake folder.
case "$HOME" in (/Users/tester|*/h0) ;; (*) echo "STOPPED: HOME ($HOME) is not a scratch home folder; this test deletes things in HOME"; exit 2;; esac
S=$1; BULK=${2:-}
export LC_ALL=C
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $1"; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
H=$HOME
OLDP="$H/Library/Mobile Documents/CloudSync~md~notesapp/Documents/MainVault"
NEWP="$H/MainVault"
reset() { rm -rf "$H/Library" "$H/MainVault" "$H/.claude" "$H/.claude.json" "$H/.zshrc" "$H/.bashrc" "$H/.zprofile" "$H/out.txt"; }
mkvault() { # mkvault DIR : fake vault with neutral names; secrets/note names are ZQX tokens that must never be printed
  d=$1; mkdir -p "$d/.notesapp/plugins/some-plugin" "$d/.claude/hooks" "$d/.git" "$d/Main/Scripts" "$d/ZQXFOLDER" "$d/.vscode"
  echo '{"a":1}' > "$d/.notesapp/app.json"; echo '{"b":2}' > "$d/.notesapp/plugins/some-plugin/data.json"
  echo '{"permissions":{}}' > "$d/.claude/settings.json"
  echo 'echo hi' > "$d/Main/Scripts/ZQXSCRIPT.sh"; echo 'ZQXSECRET-token note' > "$d/ZQXFOLDER/ZQXNOTE.md"; echo 'x' > "$d/CLAUDE.md"; echo '{}' > "$d/.vscode/settings.json"
}
run() { /bin/bash "$S" "$@" > "$H/out.txt" 2>&1; echo $? > "$H/rc.txt"; RC=$(cat "$H/rc.txt"); }
last2() { tail -2 "$H/out.txt" | tr '\n' '|'; }

echo "== bash: $(/bin/bash --version | head -1)"
chk "bash -n clean" '/bin/bash -n "$S"'

# --- A. refusals
reset; mkvault "$OLDP"; mkvault "$NEWP"
run;                                   chk "A1 no args stops" '[ $RC -ne 0 ] && grep -q "^RESULT: STOPPED" "$H/out.txt" && tail -1 "$H/out.txt" | grep -qx END'
run "$NEWP" "$OLDP";                   chk "A2 wrong order stops" 'grep -q "RESULT: STOPPED" "$H/out.txt" && ! grep -q "Step 2 of" "$H/out.txt"'
run "$OLDP" "$OLDP";                   chk "A3 same folder stops" 'grep -q "RESULT: STOPPED" "$H/out.txt"'
mkdir -p "$H/SecondVault/.notesapp"; run "$OLDP" "$H/SecondVault"; chk "A4 non-MainVault second folder stops" 'grep -q "RESULT: STOPPED. Second folder is not named MainVault" "$H/out.txt"'
run "$H/SecondVault" "$NEWP";               chk "A5 non-MainVault first folder stops" 'grep -q "RESULT: STOPPED. First folder is not named MainVault" "$H/out.txt"'
mkdir -p "$OLDP/MainVault/.notesapp"; run "$OLDP" "$OLDP/MainVault"; chk "A6 new inside CloudSync stops" 'grep -q "RESULT: STOPPED" "$H/out.txt"'
rm -rf "$OLDP/MainVault"
rm -rf "$NEWP/.notesapp"; run "$OLDP" "$NEWP"; chk "A7 new without .notesapp stops" 'grep -q "no .notesapp" "$H/out.txt"'
run "$OLDP/" "$H/nonexistent"; chk "A8 missing folder stops" 'grep -q "RESULT: STOPPED. Second argument is not a folder" "$H/out.txt"'

# --- B. clean case
reset; mkvault "$OLDP"; mkvault "$NEWP"
run "$OLDP/" "$NEWP/"   # trailing slashes like Terminal drag
chk "B1 clean run exits 0, RESULT DONE, END last" '[ $RC -eq 0 ] && tail -2 "$H/out.txt" | head -1 | grep -q "^RESULT: DONE" && tail -1 "$H/out.txt" | grep -qx END'
chk "B2 first line START" 'head -1 "$H/out.txt" | grep -q "^START switchover-check v2 (10 steps)"'
chk "B3 all 10 steps printed in order" '[ "$(grep -c "^Step [0-9]* of 10" "$H/out.txt")" = 10 ]'
chk "B4 gate clear when nothing mentions old path" 'grep -q "SWITCH GATE: clear" "$H/out.txt"'
chk "B5 same file count yes" 'grep -q "same file count: yes" "$H/out.txt"'
chk "B6 exact-old-path counts all zero" '! grep -E "exact old path in [1-9]" "$H/out.txt"'
cp "$H/out.txt" "$H/clean-out.txt"

# --- C. privacy: fake secrets/names/paths never in output
chk "C1 no fake note/folder/secret token in output" '! grep -q "ZQX" "$H/out.txt"'
chk "C2 no home path or user name in output" '! grep -q -e "/Users" -e "tester" "$H/out.txt"'
chk "C3 no 'Mobile Documents' path or MainVault path in output" '! grep -q -e "CloudSync~md" -e "Library/" "$H/out.txt"'

# --- D. mentions found and counted
reset; mkvault "$OLDP"; mkvault "$NEWP"
mkdir -p "$H/.claude/hooks" "$H/Library/LaunchAgents"
printf '{"hooks":{"Stop":[{"command":"bash %s/Main/Scripts/x.sh"}]}}\n' "$OLDP" > "$H/.claude/settings.json"
printf 'cd "%s"\n' "$OLDP" > "$H/.claude/hooks/h1.sh"
printf 'echo ZQXSECRET Mobile Documents here\n' > "$H/.claude/hooks/h2.sh"
printf 'export V=~%s\n' "${OLDP#$H}" > "$H/.zshrc"
printf '<plist><string>%s</string></plist>\n' "$OLDP" > "$H/Library/LaunchAgents/x.plist"
printf '{"a":"%s/Main"}\n' "$OLDP" > "$NEWP/.claude/local.json"
printf '{"b":"%s","c":"SecondVault"}\n' "$OLDP" > "$NEWP/.notesapp/plugins/some-plugin/data.json"
printf '{"projects":{"%s":{"trust":true}}}\n' "$OLDP" > "$H/.claude.json"
run "$OLDP" "$NEWP"
chk "D1 vault .claude exact=1" 'grep -q "vault .claude folder: files read 2; exact old path in 1" "$H/out.txt"'
chk "D2 vault .notesapp json exact=1 and SecondVault=1" 'grep -q "vault .notesapp json files: .*exact old path in 1;.*names SecondVault in 1" "$H/out.txt"'
chk "D3 user settings exact=1" 'grep -q "user settings files: files read 1; exact old path in 1" "$H/out.txt"'
chk "D4 user hooks exact=1 loose=2" 'grep -q "user hooks folder: files read 2; exact old path in 1; any CloudSync-folder word in 2" "$H/out.txt"'
chk "D5 shell file exact=1 (tilde form)" 'grep -q "shell start-up files in home: files read 1; exact old path in 1" "$H/out.txt"'
chk "D6 LaunchAgents exact=1" 'grep -q "LaunchAgents plist files: files read 1; exact old path in 1" "$H/out.txt"'
chk "D7 ~/.claude.json old key yes" 'grep -q "keyed by the OLD path.*: yes" "$H/out.txt"'
chk "D8 gate HOLD" 'grep -q "SWITCH GATE: HOLD" "$H/out.txt"'
chk "D9 still no fake tokens or paths printed" '! grep -q -e ZQX -e /Users -e tester "$H/out.txt"'
chk "D10 exit 0 and END last" '[ $RC -eq 0 ] && tail -1 "$H/out.txt" | grep -qx END'

# --- E. unreadable file is shown, not hidden (runs as non-root tester)
reset; mkvault "$OLDP"; mkvault "$NEWP"; echo hi > "$NEWP/.claude/locked.json"; chmod 000 "$NEWP/.claude/locked.json"
run "$OLDP" "$NEWP"
chk "E1 unreadable counted as 1" 'grep -q "vault .claude folder: .*unreadable 1" "$H/out.txt"'
chk "E2 unreadable makes gate HOLD" 'grep -q "SWITCH GATE: HOLD" "$H/out.txt"'
chmod 600 "$NEWP/.claude/locked.json"

# --- F. old folder contents are never read: files in OLD unreadable (mode 000) change nothing
reset; mkvault "$OLDP"; mkvault "$NEWP"; chmod 000 "$OLDP/ZQXFOLDER/ZQXNOTE.md" "$OLDP/CLAUDE.md"
run "$OLDP" "$NEWP"
chk "F1 unreadable files in OLD cause no unreadable count and no problem" 'grep -q "files that could not be read: 0" "$H/out.txt" && grep -q "find or read problems reported: 0" "$H/out.txt"'
chmod 600 "$OLDP/ZQXFOLDER/ZQXNOTE.md" "$OLDP/CLAUDE.md"

# --- G. recent change counts: touch a file in OLD now vs make it old
reset; mkvault "$OLDP"; mkvault "$NEWP"
find "$OLDP" -type f -exec touch -t 202001010000 {} +
run "$OLDP" "$NEWP"; chk "G1 old-folder recent changes 0 when all old" 'grep -q "files changed in the OLD folder in the last 1 day: 0; last 7 days: 0" "$H/out.txt"'
touch "$OLDP/CLAUDE.md"
run "$OLDP" "$NEWP"; chk "G2 one recent change seen in OLD" 'grep -q "files changed in the OLD folder in the last 1 day: 1; last 7 days: 1" "$H/out.txt"'
chk "G3 file-count difference reported when counts differ" 'echo more > "$NEWP/extra.md"; run "$OLDP" "$NEWP"; grep -q "file count difference (old vs new): 1" "$H/out.txt" && grep -q "same file count: no" "$H/out.txt"'

# --- H. notesapp list + history folders
reset; mkvault "$OLDP"; mkvault "$NEWP"
mkdir -p "$H/Library/Application Support/notesapp"
printf '{"vaults":{"a":{"path":"%s"},"b":{"path":"%s"}}}\n' "$OLDP" "$NEWP" > "$H/Library/Application Support/notesapp/notesapp.json"
KO=$(printf '%s' "$OLDP" | sed 's/[^A-Za-z0-9]/-/g'); KN=$(printf '%s' "$NEWP" | sed 's/[^A-Za-z0-9]/-/g')
mkdir -p "$H/.claude/projects/$KO/memory" "$H/.claude/projects/$KN" "$H/.claude/projects/${KO}-Main-Scripts"
echo '{}' > "$H/.claude/projects/$KO/s1.jsonl"; echo '{}' > "$H/.claude/projects/$KO/s2.jsonl"; echo m > "$H/.claude/projects/$KO/memory/MEMORY.md"
run "$OLDP" "$NEWP"
chk "H1 both vaults listed" 'grep -q "old CloudSync copy listed: yes; new copy listed: yes" "$H/out.txt"'
chk "H2 old history 2 sessions 1 memory" 'grep -q "old MainVault path: exists yes; saved sessions 2; auto-memory files 1" "$H/out.txt"'
chk "H3 new history exists, 0 sessions" 'grep -q "new MainVault path: exists yes; saved sessions 0" "$H/out.txt"'
chk "H4 subfolder history counted" 'grep -q "anywhere under MainVault (any subfolder): 3; of those under the old CloudSync path: 2" "$H/out.txt"'
chk "H5 no key names printed" '! grep -q -e "Users-tester" "$H/out.txt"'

# --- I. git branch (copy host git into the namespace if present)
reset; mkvault "$OLDP"; mkvault "$NEWP"; rm -rf "$NEWP/.git"
GB=${MACISH_GIT:-$(command -v git)}
if [ -n "$GB" ]; then
  mkdir -p "$H/sh"; case "$GB" in (/usr/bin/*) ;; (*) cp "$GB" "$H/sh/git"; PATH="$H/sh:$PATH"; export PATH;; esac   # a real Mac has its own git in /usr/bin: do not copy it
  ( cd "$NEWP" && git init -q . && git config user.email t@example.invalid && git config user.name t && git add -A && git commit -qm init ) >/dev/null 2>&1
  rm -f "$NEWP/CLAUDE.md"; echo changed >> "$NEWP/ZQXFOLDER/ZQXNOTE.md"
  printf 'remote = %s\n' "$OLDP" >> "$NEWP/.git/config"
  run "$OLDP" "$NEWP"
  chk "I1 git: missing 1, changed 1" 'grep -q "tracked files missing from disk in the new folder: 1 (git exit status 0)" "$H/out.txt" && grep -q "changed since the last commit in the new folder: 2" "$H/out.txt"'
  chk "I2 git config mention counted" 'grep -q "git config file: files read 1; exact old path in 1" "$H/out.txt"'
  chk "I3 git steps print no names" '! grep -q ZQX "$H/out.txt"'
else echo "SKIP I (no git found)"; fi

# --- K. v2 additions (review F1 to F3)
reset; mkvault "$OLDP"; mkvault "$NEWP"
mkdir -p "$H/.claude/plugins/cache/p1/hooks" "$H/.claude/plugins/cache/p1/node_modules/x" "$H/.claude/plugins/cache/p2"
printf '{"hooks":{"Stop":[{"command":"%s/x.sh"}]}}\n' "$OLDP" > "$H/.claude/plugins/cache/p1/hooks/hooks.json"
printf '{"cmd":"%s"}\n' "$OLDP" > "$H/.claude/plugins/cache/p1/node_modules/x/settings.json"
printf '{"args":["--vault","%s/Main"]}\n' "$OLDP" > "$H/.claude/plugins/cache/p2/.mcp.json"
printf 'text %s\n' "$OLDP" > "$H/.claude/plugins/cache/p2/README.md"
run "$OLDP" "$NEWP"
chk "K1 plugin hooks.json and .mcp.json counted (2 of 2), node_modules and README skipped" 'grep -q "plugin settings files.*: files read 2; exact old path in 2" "$H/out.txt"'
chk "K2 plugin mention makes gate HOLD" 'grep -q "SWITCH GATE: HOLD" "$H/out.txt"'
chk "K3 gate names the places not scanned" 'grep -q "places NOT scanned" "$H/out.txt"'
reset; mkvault "$OLDP"; mkvault "$NEWP"
printf '{"projects":{"%s":{"x":1},"%s/Main":{"y":2}},"mcpServers":{"s":{"args":["--vault","%s/Main"]}}}\n' "$OLDP" "$OLDP" "$OLDP" > "$H/.claude.json"
run "$OLDP" "$NEWP"
chk "K4 claude.json: whole-folder key not counted, subfolder key and server argument counted (2)" 'grep -q "NOT the whole-folder record.*: 2" "$H/out.txt"'
chk "K5 gate is LOOK, not clear" 'grep -q "SWITCH GATE: LOOK" "$H/out.txt" && ! grep -q "SWITCH GATE: clear" "$H/out.txt"'
printf '{"projects":{"%s":{"x":1}}}\n' "$OLDP" > "$H/.claude.json"
run "$OLDP" "$NEWP"
chk "K6 claude.json with only the whole-folder key: 0 other, gate clear" 'grep -q "NOT the whole-folder record.*: 0" "$H/out.txt" && grep -q "SWITCH GATE: clear for the places scanned" "$H/out.txt"'
chk "K7 process line carries the hint" 'grep -q "trust Activity Monitor" "$H/out.txt"'
if [ -n "$GB" ]; then
  # fsmonitor trap: a program named in .git/config that must NOT run. Control: plain git status DOES run it.
  reset; mkvault "$OLDP"; mkvault "$NEWP"; rm -rf "$NEWP/.git"
  ( cd "$NEWP" && git init -q . && git config user.email t@example.invalid && git config user.name t && git add -A && git commit -qm init ) >/dev/null 2>&1
  printf '#!/bin/bash\ntouch "$HOME/TRAP-RAN"\nprintf "\\0"\n' > "$H/trap.sh"; chmod +x "$H/trap.sh"
  ( cd "$NEWP" && git config core.fsmonitor "$H/trap.sh" && git config core.hooksPath "$H/hooks-trap" ) >/dev/null 2>&1
  mkdir -p "$H/hooks-trap"; printf '#!/bin/bash\ntouch "$HOME/HOOK-RAN"\n' > "$H/hooks-trap/post-index-change"; chmod +x "$H/hooks-trap/post-index-change"
  rm -f "$H/TRAP-RAN" "$H/HOOK-RAN"
  ( cd "$NEWP" && git status --porcelain ) >/dev/null 2>&1; echo "x" >> "$NEWP/ZQXFOLDER/ZQXNOTE.md"; ( cd "$NEWP" && git status --porcelain ) >/dev/null 2>&1
  chk "K8 control: plain git status runs the fsmonitor trap (so the test can detect it)" '[ -f "$H/TRAP-RAN" ]'
  rm -f "$H/TRAP-RAN" "$H/HOOK-RAN"
  run "$OLDP" "$NEWP"
  chk "K9 the check runs git (counts printed) but the trap and the hook did NOT run" 'grep -q "tracked files changed since the last commit in the new folder: 1" "$H/out.txt" && [ ! -f "$H/TRAP-RAN" ] && [ ! -f "$H/HOOK-RAN" ]'
fi

# --- J. bulk (the owner's scale or bigger): 6,500 folders, 26,000 files, 1,500 json in .notesapp, 60 user hook files
if [ "$BULK" = bulk ]; then
  reset; mkvault "$OLDP"; mkvault "$NEWP"
  for root in "$OLDP" "$NEWP"; do
    i=0; while [ $i -lt 6500 ]; do d="$root/B$((i/100))/F$i"; mkdir -p "$d"; i=$((i+1)); done
  done
  # files: 4 per folder = 26,000 per tree (use xargs-style batches to stay quick)
  for root in "$OLDP" "$NEWP"; do
    find "$root" -type d -name 'F*' | while IFS= read -r d; do for n in 1 2 3 4; do : > "$d/n$n.md"; done; done
  done
  i=0; while [ $i -lt 1500 ]; do echo '{}' > "$NEWP/.notesapp/plugins/some-plugin/j$i.json"; i=$((i+1)); done
  mkdir -p "$H/.claude/hooks"; i=0; while [ $i -lt 60 ]; do echo ok > "$H/.claude/hooks/h$i.sh"; i=$((i+1)); done
  S0=$(date +%s)
  /bin/bash "$S" "$OLDP" "$NEWP" > "$H/out.txt" 2>&1; RC=$?
  S1=$(date +%s)
  echo "bulk run seconds: $((S1-S0))"
  chk "J1 bulk exits 0, DONE, END" '[ $RC -eq 0 ] && tail -2 "$H/out.txt" | head -1 | grep -q "^RESULT: DONE" && tail -1 "$H/out.txt" | grep -qx END'
  chk "J2 bulk counts 6,500+ folders and 26,000+ files" 'grep -E "^old folder: folders 65[0-9][0-9], files 26[0-9]{3}" "$H/out.txt" >/dev/null'
  chk "J3 bulk .notesapp scanned 1500+ files" 'grep -Eq "vault .notesapp json files: files read 15[0-9][0-9]" "$H/out.txt"'
  chk "J4 bulk output has no names" '! grep -q -e ZQX -e /Users -e tester "$H/out.txt"'
  grep -c . "$H/out.txt" | sed 's/^/bulk output lines: /'
fi
echo "== TOTAL pass=$PASS fail=$FAIL"
[ $FAIL -eq 0 ]
