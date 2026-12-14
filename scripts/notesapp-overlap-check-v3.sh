#!/bin/bash
# notesapp-overlap-check-v3.sh (v3, 2026-12-13)  READ-ONLY check of the 6 questions (questions Q1 to Q6 below)
# v2 change: if something exists but can't be read (e.g. a macOS privacy block), the answer is "unknown", never "no".
# v3 change: a folder only counts as enterable if `ls -A` on it succeeds (its exit status), and a folder that exists but
#   can't be entered makes every question under it "unknown" (Q1, Q2, Q3, Q4, Q5), never "no".
# - Never runs, sources or imports anything it inspects. Never runs `notesapp`, `claude` or any hook.
# - Writes nothing: no files, no temp files, no here-docs, no process substitution, no EXIT trap.
# - Never opens a note. Reads only: folder names under two skills folders, up to four settings files and one hook file (grep counts).
# - Prints only fixed words, yes/no/unknown and numbers. Never a file name, path, key or text from a file. Output stays on your terminal.
# - Everything is INFERRED from file text/names: "no" means "pattern not found", not proof.
# Usage: bash notesapp-overlap-check-v3.sh [path-to-MainVault-folder]     (default tried: ~/MainVault)
# The last line must be "=== Done." If it is missing, the check stopped early: tell Claude.
export LC_ALL=C
say() { printf '%s\n' "$1"; }
yn() { if [ "$1" -gt 0 ] 2>/dev/null; then echo yes; else echo no; fi; }
UNK="unknown (found but cannot read it)"
say "=== notesapp-overlap-check-v3: read-only. Started. ==="
say "bash version: ${BASH_VERSION:-unknown}"

CLAUDE="$HOME/.claude"
NBOX="${1:-$HOME/MainVault}"
while [ "${#NBOX}" -gt 1 ] && [ "${NBOX%/}" != "$NBOX" ]; do NBOX="${NBOX%/}"; done
FAILS=0

# a folder is usable only if it is a folder, has x permission and `ls -A` on it succeeds (nothing printed)
can_enter() { [ -d "$1" ] && [ -x "$1" ] && ls -A "$1" >/dev/null 2>&1; }
# true if the folder exists (even as a broken link) but cannot be entered
blocked() { { [ -e "$1" ] || [ -L "$1" ]; } && ! can_enter "$1"; }
CLBLOCK=0; blocked "$CLAUDE" && CLBLOCK=1

# count lines in file $1 matching fixed text $2 (-F) ; sets N and OK(1 ok / 0 unreadable or error)
cnt_fixed() {
  N=0; OK=0
  [ -f "$1" ] && [ -r "$1" ] || return 0
  N=$(grep -a -c -F -e "$2" "$1" 2>/dev/null); rc=$?
  if [ "$rc" -le 1 ]; then OK=1; N=${N:-0}; else N=0; fi
}
# count regex matches (case-insensitive) in file $1 ; sets N and OK
cnt_re() {
  N=0; OK=0
  [ -f "$1" ] && [ -r "$1" ] || return 0
  grep -a -q -i -e "$2" "$1" 2>/dev/null; rc=$?
  if [ "$rc" -le 1 ]; then
    OK=1
    N=$(grep -a -o -i -e "$2" "$1" 2>/dev/null | wc -l | tr -d ' '); N=${N:-0}
  fi
}
# count entries in folder $1 whose names look Notesapp-ish ; sets TOTAL, N, OK
cnt_dir() {
  TOTAL=0; N=0; OK=0
  can_enter "$1" && [ -r "$1" ] || return 0
  OK=1
  for d in "$1"/* "$1"/.[!.]*; do
    [ -e "$d" ] || [ -L "$d" ] || continue
    TOTAL=$((TOTAL+1))
    b="${d##*/}"
    case "$b" in
      ([Nn]otesapp*|[Jj]son-[Cc]anvas*|[Dd]efuddle*|[Kk]nap*) N=$((N+1));;
    esac
  done
}

# ---- Q1
say "--- Q1: user-level skills folder (~/.claude/skills)"
if [ "$CLBLOCK" = 1 ]; then
  FAILS=$((FAILS+1)); say "~/.claude exists but cannot be entered"; say "Q1 answer: $UNK"
elif [ -d "$CLAUDE/skills" ]; then
  say "skills folder found: yes"
  cnt_dir "$CLAUDE/skills"
  if [ "$OK" = 1 ]; then
    say "entries in it: $TOTAL"
    say "Q1 entries named notesapp*/json-canvas*/defuddle*/knap* (any capitals): $N"
    say "Q1 answer: $(yn $N)"
  else
    FAILS=$((FAILS+1)); say "Q1 answer: $UNK"
  fi
elif [ -e "$CLAUDE/skills" ] || [ -L "$CLAUDE/skills" ]; then
  FAILS=$((FAILS+1)); say "skills path exists but is not a readable folder"; say "Q1 answer: $UNK"
else
  say "skills folder found: no"; say "Q1 answer: no"
fi

# ---- Q2
say "--- Q2: is the Notesapp plugin installed in Claude Code (file hint only)"
IP="$CLAUDE/plugins/installed_plugins.json"
if [ "$CLBLOCK" = 1 ] || blocked "$CLAUDE/plugins"; then
  FAILS=$((FAILS+1)); say "installed_plugins.json: its folder cannot be entered"; say "Q2 answer: $UNK"
elif [ -e "$IP" ]; then
  cnt_fixed "$IP" '"notesapp@'
  if [ "$OK" = 1 ]; then
    say "installed_plugins.json found: yes; lines naming notesapp@...: $N"
    say "Q2 answer: $(yn $N)  (listed is not the same as switched on; /plugin shows that)"
  else
    FAILS=$((FAILS+1)); say "installed_plugins.json found: yes"; say "Q2 answer: $UNK"
  fi
else
  say "installed_plugins.json found: no"
  say "Q2 answer: cannot tell from files. Please look at /plugin in Claude Code and tell Claude yes/no."
fi

# ---- Q3
say "--- Q3: MCP server entries naming notesapp (any capitals)"
PAT='"[A-Za-z0-9_.-]*notesapp[A-Za-z0-9_.-]*"[[:space:]]*:[[:space:]]*{'
q3=0; q3unk=0; seen=0
if [ "$CLBLOCK" = 1 ] || blocked "$NBOX" || blocked "$HOME/Library/Application Support/Claude"; then
  [ "$CLBLOCK" = 1 ] && q3unk=$((q3unk+1))
  blocked "$NBOX" && q3unk=$((q3unk+1))
  blocked "$HOME/Library/Application Support/Claude" && q3unk=$((q3unk+1))
fi
for f in "$HOME/.claude.json" "$NBOX/.mcp.json" "$CLAUDE/settings.json" "$HOME/Library/Application Support/Claude/claude_desktop_config.json"; do
  if [ -e "$f" ]; then
    seen=$((seen+1))
    cnt_re "$f" "$PAT"
    if [ "$OK" = 1 ]; then q3=$((q3+N)); else q3unk=$((q3unk+1)); fi
  fi
done
say "settings files found (of 4 checked): $seen; matching entries: $q3; files found but unreadable: $q3unk"
if [ "$q3" -gt 0 ]; then
  say "Q3 answer: yes"
elif [ "$q3unk" -gt 0 ]; then
  FAILS=$((FAILS+1)); say "Q3 answer: $UNK for $q3unk file(s); none of the readable ones matched"
else
  say "Q3 answer: no  (does not cover plugin-provided servers; /mcp in Claude Code shows those; a count is not a server count)"
fi

# ---- Q4
say "--- Q4: MainVault project skills folder"
if blocked "$NBOX"; then
  FAILS=$((FAILS+1)); say "MainVault folder exists but cannot be entered"; say "Q4 answer: $UNK"
elif [ -d "$NBOX" ]; then
  say "MainVault folder found: yes"
  if blocked "$NBOX/.claude"; then
    FAILS=$((FAILS+1)); say "MainVault/.claude exists but cannot be entered"; say "Q4 answer: $UNK"
  elif [ -d "$NBOX/.claude/skills" ]; then
    cnt_dir "$NBOX/.claude/skills"
    if [ "$OK" = 1 ]; then
      say ".claude/skills found: yes; entries: $TOTAL"
      say "Q4 entries named notesapp*/json-canvas*/defuddle*/knap* (any capitals): $N"
      say "Q4 answer: $(yn $N)"
    else
      FAILS=$((FAILS+1)); say ".claude/skills found: yes"; say "Q4 answer: $UNK"
    fi
  elif [ -e "$NBOX/.claude/skills" ] || [ -L "$NBOX/.claude/skills" ]; then
    FAILS=$((FAILS+1)); say "Q4 answer: $UNK"
  elif can_enter "$NBOX"; then
    say ".claude/skills found: no"; say "Q4 answer: no"
  else
    FAILS=$((FAILS+1)); say "MainVault folder exists but cannot be read"; say "Q4 answer: $UNK"
  fi
else
  say "MainVault folder found: no (pass its path as the first argument)"
  say "Q4 answer: cannot tell"
fi

# ---- Q5
say "--- Q5: notesapp-skill-gate.py"
G="$CLAUDE/hooks/notesapp-skill-gate.py"
if [ "$CLBLOCK" = 1 ] || blocked "$CLAUDE/hooks"; then
  FAILS=$((FAILS+1)); say "hooks folder exists but cannot be entered"; say "Q5 answer: $UNK"
elif [ -e "$G" ] || [ -L "$G" ]; then
  [ -L "$G" ] && say "note: it is a symlink"
  cnt_fixed "$G" 'notesapp:'; a=$N; aok=$OK
  cnt_fixed "$G" 'notesapp-'; b=$N; bok=$OK
  if [ "$aok" = 1 ] && [ "$bok" = 1 ]; then
    say "file found: yes"
    say "lines containing the new-style text 'notesapp:' : $a"
    say "lines containing old-style text 'notesapp-'   : $b"
    say "Q5 answer (mentions 'notesapp:'): $(yn $a)"
  else
    FAILS=$((FAILS+1)); say "file found: yes"; say "Q5 answer: $UNK"
  fi
else
  say "file found: no"; say "Q5 answer: no (file missing)"
fi

# ---- Q6
say "--- Q6: Notesapp CLI and app"
if command -v notesapp >/dev/null 2>&1; then say "notesapp command on PATH: yes"; else say "notesapp command on PATH: no"; fi
if command -v pgrep >/dev/null 2>&1; then
  pgrep -x Notesapp >/dev/null 2>&1; rc=$?
  if [ "$rc" = 0 ]; then say "Notesapp app running now: yes"
  elif [ "$rc" = 1 ]; then say "Notesapp app running now: no"
  else FAILS=$((FAILS+1)); say "Notesapp app running now: unknown (pgrep failed)"; fi
else
  FAILS=$((FAILS+1)); say "Notesapp app running now: unknown (pgrep not found)"
fi
say "Q6 answer: whether the CLI is switched on in Notesapp's Settings can't be read from here; check it by eye and tell Claude yes/no."

say "--- Summary: questions answered 'unknown' because something could not be read: $FAILS"
[ "$FAILS" -gt 0 ] && say "If that is above 0, macOS may be blocking Terminal (System Settings > Privacy & Security > Files and Folders / Full Disk Access). Tell Claude; do not change settings just for this."
say "=== Done. ==="
