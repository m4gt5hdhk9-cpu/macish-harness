#!/bin/bash
# switchover-check-v2.sh  (v2, 2026-12-14)  READ-ONLY check for the MainVault switch-over (after the copy-out).
# Usage:  bash switchover-check-v2.sh <OLD MainVault folder in CloudSync Drive> <NEW MainVault folder, ~/MainVault>
#         (drag the CloudSync one first, then the new one; the script refuses the wrong order)
# What it does: counts and yes/no only. It answers "what still points at the OLD CloudSync copy?" and
#   "is anything still changing in the OLD copy?". It never prints a file name, folder name, note name, file
#   contents, key, token or path. Fixed words and numbers only. Output goes to your Terminal only.
# What it never does: write, move, rename, delete, download, upload, run a hook, open a file in an app.
#   It reads file TEXT only for the NEW folder and for small settings files in your home folder. It never
#   reads the contents of any file inside the OLD CloudSync folder (so nothing is downloaded from CloudSync);
#   for the OLD folder it only walks it (lists names and times with find, never opens a file).
# Nothing here writes a temp file: no here-docs, no process substitution, no trap, no sudo, no network.
# First line must be START and the last two must be a RESULT: line then END. Anything else = FAILED, tell Claude
#   the last "Step N of 10" line you saw.

export LC_ALL=C
say() { printf '%s\n' "$1"; }
NSTEPS=10
step() { say ""; say "Step $1 of $NSTEPS: $2"; }
stop() { say "RESULT: STOPPED. $1 Nothing was changed."; say "END"; exit 1; }
yn() { if [ "$1" -gt 0 ]; then printf 'yes'; else printf 'no'; fi; }

say "START switchover-check v2 ($NSTEPS steps)"
say "bash version: ${BASH_VERSION:-unknown}"

[ $# -eq 2 ] || stop "Need exactly two folders: the OLD CloudSync MainVault first, the NEW ~/MainVault second."
OLD=$1; NEW=$2
# Terminal adds a trailing slash when you drag a folder in: remove trailing slashes (keep a lone "/")
while [ "${#OLD}" -gt 1 ] && [ "${OLD%/}" != "$OLD" ]; do OLD=${OLD%/}; done
while [ "${#NEW}" -gt 1 ] && [ "${NEW%/}" != "$NEW" ]; do NEW=${NEW%/}; done
[ -n "${HOME:-}" ] || stop "HOME is not set."

# ---------------------------------------------------------------- Step 1: refusals
step 1 "folder and safety checks"
[ -d "$OLD" ] || stop "First argument is not a folder."
[ -d "$NEW" ] || stop "Second argument is not a folder."
[ "${OLD##*/}" = "MainVault" ] || stop "First folder is not named MainVault."
[ "${NEW##*/}" = "MainVault" ] || stop "Second folder is not named MainVault."
[ "$OLD" != "$NEW" ] || stop "Both arguments are the same folder."
OLD_IN_CLOUDSYNC=no; NEW_IN_CLOUDSYNC=no
case "$OLD" in (*"/Mobile Documents/"*|*"/CloudDocs/"*) OLD_IN_CLOUDSYNC=yes;; esac
case "$NEW" in (*"/Mobile Documents/"*|*"/CloudDocs/"*) NEW_IN_CLOUDSYNC=yes;; esac
say "first folder is inside CloudSync Drive: $OLD_IN_CLOUDSYNC"
say "second folder is inside CloudSync Drive: $NEW_IN_CLOUDSYNC"
[ "$OLD_IN_CLOUDSYNC" = yes ] || stop "First folder is not inside CloudSync Drive (wrong order, or the old copy is already gone)."
[ "$NEW_IN_CLOUDSYNC" = no ] || stop "Second folder is inside CloudSync Drive, so it is not the new local copy."
[ -d "$NEW/.notesapp" ] || stop "Second folder has no .notesapp folder directly inside."
case "$NEW" in ("$OLD"/*) stop "Second folder is inside the first.";; esac
case "$OLD" in ("$NEW"/*) stop "First folder is inside the second.";; esac
say "both are folders named MainVault; new one has .notesapp: yes"
OLDT="~${OLD#$HOME}"
case "$OLD" in ("$HOME"/*) ;; (*) OLDT="$OLD";; esac
say "old folder is under your home folder: $(case "$OLD" in ("$HOME"/*) printf yes;; (*) printf no;; esac)"

# ---------------------------------------------------------------- helpers
num() { # num VALUE -> N (digits only; anything else becomes 0 and sets BADNUM=1)
  N=0
  case "$1" in ''|*[!0-9\ ]*) BADNUM=1;; (*) N=$(($1 + 0));; esac
}
BADNUM=0
# fcount PATH [find args...]: count of files (-type f) under PATH with extra find args; FC = count, FR = find exit status
fcount() {
  OUT=$(find "$@" -type f -print 2>/dev/null; echo "FINDRC=$?")
  FR=${OUT##*FINDRC=}
  BODY=${OUT%FINDRC=*}
  if [ -z "$BODY" ]; then FC=0; else FC=$(printf '%s' "$BODY" | wc -l); num "$FC"; FC=$N; fi
}
# dcount PATH [find args...]: same for directories (-type d)
dcount() {
  OUT=$(find "$@" -type d -print 2>/dev/null; echo "FINDRC=$?")
  FR=${OUT##*FINDRC=}
  BODY=${OUT%FINDRC=*}
  if [ -z "$BODY" ]; then FC=0; else FC=$(printf '%s' "$BODY" | wc -l); num "$FC"; FC=$N; fi
}
FINDPROB=0
chkfind() { if [ "$FR" != "0" ]; then FINDPROB=$((FINDPROB + 1)); fi; }

# scan LABEL FIND-ARGS...: read the text of every file the find lists; count files that
#   EX = contain the exact OLD path (full, or with ~)      LO = contain any CloudSync-folder word
#   BR = contain the word SecondVault                            UN = could not be read     AL = files read
# Names are never printed. grep -q only (no output). A file that cannot be read counts as UN (shown, never hidden).
scan() {
  LAB=$1; shift
  OUT=$(find "$@" -type f -print 2>/dev/null; echo "FINDRC=$?")
  FR=${OUT##*FINDRC=}; BODY=${OUT%FINDRC=*}
  chkfind
  if [ -z "$BODY" ]; then EX=0; LO=0; BR=0; UN=0; AL=0
  else
    RES=$(printf '%s' "$BODY" | { ex=0; lo=0; br=0; un=0; al=0
      while IFS= read -r f; do
        [ -n "$f" ] || continue
        al=$((al + 1))
        grep -a -q -F -e "$OLD" -e "$OLDT" "$f" 2>/dev/null; r=$?
        if [ "$r" -eq 0 ]; then ex=$((ex + 1)); elif [ "$r" -ge 2 ]; then un=$((un + 1)); fi
        grep -a -q -F -e "Mobile Documents" -e "Mobile%20Documents" -e 'Mobile\ Documents' -e "CloudSync~md~notesapp" -e "com~apple~CloudDocs" "$f" 2>/dev/null; r=$?
        if [ "$r" -eq 0 ]; then lo=$((lo + 1)); fi
        grep -a -q -F -e "SecondVault" "$f" 2>/dev/null; r=$?
        if [ "$r" -eq 0 ]; then br=$((br + 1)); fi
        if [ $((al % 500)) -eq 0 ]; then printf '  (still working: %s files read)\n' "$al" >&2; fi
      done
      printf '%s %s %s %s %s\n' "$ex" "$lo" "$br" "$un" "$al"; })
    set -- $RES
    EX=${1:-0}; LO=${2:-0}; BR=${3:-0}; UN=${4:-0}; AL=${5:-0}
    num "$EX"; EX=$N; num "$LO"; LO=$N; num "$BR"; BR=$N; num "$UN"; UN=$N; num "$AL"; AL=$N
  fi
  say "$LAB: files read $AL; exact old path in $EX; any CloudSync-folder word in $LO; names SecondVault in $BR; unreadable $UN; find status $FR"
  T_EX=$((T_EX + EX)); T_UN=$((T_UN + UN)); T_BR=$((T_BR + BR))
}
T_EX=0; T_UN=0; T_BR=0

# ---------------------------------------------------------------- Step 2: folders (counts and times only; nothing in OLD is read)
step 2 "old and new folder sizes and recent changes (lists only; the old folder's contents are not read)"
say "(working: counting the old CloudSync folder; this can take a minute)"
fcount "$OLD"; chkfind; OF=$FC; ORC=$FR
dcount "$OLD"; chkfind; OD=$FC
fcount "$NEW"; chkfind; NF=$FC
dcount "$NEW"; chkfind; ND=$FC
say "old folder: folders $OD, files $OF"
say "new folder: folders $ND, files $NF"
if [ "$OF" -ge "$NF" ]; then DIFF=$((OF - NF)); else DIFF=$((NF - OF)); fi
say "file count difference (old vs new): $DIFF"
say "same file count: $(if [ "$DIFF" -eq 0 ]; then printf yes; else printf no; fi)  (the new one may gain a few files the first time Notesapp opens it)"
fcount "$OLD" -mtime -1; chkfind; O1=$FC
fcount "$OLD" -mtime -7; chkfind; O7=$FC
fcount "$NEW" -mtime -1; chkfind; N1=$FC
fcount "$NEW" -mtime -7; chkfind; N7=$FC
say "files changed in the OLD folder in the last 1 day: $O1; last 7 days: $O7"
say "files changed in the NEW folder in the last 1 day: $N1; last 7 days: $N7"
say "(CloudSync syncing can also bump times; judge by the trend over several runs, not one number)"

# ---------------------------------------------------------------- Step 3: vault text files in the NEW copy
step 3 "text files in the NEW folder that mention the old CloudSync path (new folder only)"
scan "vault .claude folder" "$NEW/.claude"
scan "vault .notesapp json files" "$NEW/.notesapp" -name '*.json'
if [ -d "$NEW/.vscode" ]; then scan "vault .vscode folder" "$NEW/.vscode"; else say "vault .vscode folder: not present"; fi
scan "vault top-level files" "$NEW" -maxdepth 1
if [ -d "$NEW/Main/Scripts" ]; then scan "vault Main/Scripts folder" "$NEW/Main/Scripts"; else say "vault Main/Scripts folder: not present"; fi
say "(the copy-out run already counted the whole vault; these split it by place)"

# ---------------------------------------------------------------- Step 4: git in the NEW copy
step 4 "git inside the NEW folder (read-only commands, no index writes)"
if [ -d "$NEW/.git" ]; then
  if [ -f "$NEW/.git/config" ]; then scan "git config file" "$NEW/.git/config"; fi
  if [ -d "$NEW/.git/hooks" ]; then scan "git hooks (sample files excluded)" "$NEW/.git/hooks" ! -name '*.sample'; else say "git hooks: none"; fi
  GITOK=yes
  if command -v xcode-select >/dev/null 2>&1; then
    xcode-select -p >/dev/null 2>&1 || GITOK=no
  fi
  GITFOUND=yes
  command -v git >/dev/null 2>&1 || { GITOK=no; GITFOUND=no; }
  if [ "$GITOK" = yes ]; then
    G1=$(git -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "$NEW" --no-optional-locks ls-files -d 2>/dev/null; echo "GITRC=$?")
    GR=${G1##*GITRC=}; GB=${G1%GITRC=*}
    if [ -z "$GB" ]; then GN=0; else GN=$(printf '%s' "$GB" | wc -l); num "$GN"; GN=$N; fi
    say "tracked files missing from disk in the new folder: $GN (git exit status $GR)"
    G2=$(git -c core.fsmonitor=false -c core.hooksPath=/dev/null -C "$NEW" --no-optional-locks status --porcelain --untracked-files=no 2>/dev/null; echo "GITRC=$?")
    GR2=${G2##*GITRC=}; GB2=${G2%GITRC=*}
    if [ -z "$GB2" ]; then GM=0; else GM=$(printf '%s' "$GB2" | wc -l); num "$GM"; GM=$N; fi
    say "tracked files changed since the last commit in the new folder: $GM (git exit status $GR2)"
  else
    if [ "$GITFOUND" = no ]; then say "git program: not found, git checks skipped"; else say "git program: not run (Apple's developer tools are not installed, so running git could pop up an installer). Skipped."; fi
  fi
else
  say "new folder has no .git folder: no git checks"
fi

V_EX=$T_EX
# ---------------------------------------------------------------- Step 5: user-level Claude Code settings and hooks (these apply to EVERY folder)
step 5 "your user-level Claude Code files in ~/.claude (they apply in every folder)"
CD="$HOME/.claude"
PRE5=$T_EX
if [ -d "$CD" ]; then
  scan "user settings files" "$CD" -maxdepth 1 -name 'settings*.json'
  if [ -f "$CD/CLAUDE.md" ]; then scan "user CLAUDE.md" "$CD/CLAUDE.md"; else say "user CLAUDE.md: not present"; fi
  if [ -d "$CD/hooks" ]; then scan "user hooks folder" "$CD/hooks"; else say "user hooks folder: not present"; fi
  for sub in commands rules agents; do
    if [ -d "$CD/$sub" ]; then scan "user $sub folder" "$CD/$sub"; else say "user $sub folder: not present"; fi
  done
  if [ -d "$CD/skills" ]; then scan "user skills folder" "$CD/skills"; else say "user skills folder: not present"; fi
  if [ -d "$CD/plugins" ]; then
    scan "plugin settings files (hooks, mcp, plugin, install records; node_modules skipped)" "$CD/plugins" -maxdepth 9 -name node_modules -prune -o \( -name 'hooks.json' -o -name 'plugin.json' -o -name '.mcp.json' -o -name 'mcp.json' -o -name 'installed_plugins.json' -o -name 'known_marketplaces.json' -o -name 'settings.json' -o -name 'settings.local.json' \)
  else say "user plugins folder: not present"; fi
else
  say "~/.claude folder: not present"
fi
U_EX=$((T_EX - PRE5))

# ---------------------------------------------------------------- Step 6: shell profiles, LaunchAgents, cron
step 6 "shell start-up files, LaunchAgents and cron (anything that could start a job by itself)"
PRE=$T_EX
scan "shell start-up files in home" "$HOME" -maxdepth 1 \( -name '.zshrc' -o -name '.zprofile' -o -name '.zshenv' -o -name '.zlogin' -o -name '.bash_profile' -o -name '.bashrc' -o -name '.profile' \)
if [ -d "$HOME/Library/LaunchAgents" ]; then scan "LaunchAgents plist files" "$HOME/Library/LaunchAgents" -maxdepth 1 -name '*.plist'; else say "LaunchAgents folder: not present"; fi
if command -v crontab >/dev/null 2>&1; then
  C1=$(crontab -l 2>&1; echo "CRONRC=$?")
  CR=${C1##*CRONRC=}; CB=${C1%CRONRC=*}
  CX=$(printf '%s' "$CB" | grep -c -F -e "$OLD" -e "$OLDT" -e "Mobile Documents"); num "$CX"; CX=$N
  say "cron: lines mentioning the old CloudSync path or folder word: $CX (crontab exit status $CR; status 1 usually just means no crontab)"
  T_EX=$((T_EX + CX))
else
  say "cron: crontab program not found"
fi
J_EX=$((T_EX - PRE))

# ---------------------------------------------------------------- Step 7: Claude Code's own records
step 7 "Claude Code's saved history and per-folder records"
KEY_OLD=$(printf '%s' "$OLD" | sed 's/[^A-Za-z0-9]/-/g')
KEY_NEW=$(printf '%s' "$NEW" | sed 's/[^A-Za-z0-9]/-/g')
PD="$CD/projects"
if [ -d "$PD" ]; then
  for which in old new; do
    if [ "$which" = old ]; then K=$KEY_OLD; else K=$KEY_NEW; fi
    if [ -d "$PD/$K" ]; then
      fcount "$PD/$K" -maxdepth 1 -name '*.jsonl'; chkfind; TJ=$FC
      fcount "$PD/$K/memory"; TM=$FC
      say "history folder for the $which MainVault path: exists yes; saved sessions $TJ; auto-memory files $TM"
    else
      say "history folder for the $which MainVault path: exists no"
    fi
  done
  dcount "$PD" -maxdepth 1 -name '*MainVault*'; chkfind; PA=$FC
  dcount "$PD" -maxdepth 1 -name '*Mobile-Documents*MainVault*'; chkfind; PB=$FC
  say "history folders anywhere under MainVault (any subfolder): $PA; of those under the old CloudSync path: $PB"
else
  say "~/.claude/projects: not present"
fi
CJO=0
if [ -f "$HOME/.claude.json" ]; then
  KO=$(grep -a -c -F -e "\"$OLD\"" "$HOME/.claude.json" 2>/dev/null); KOR=$?
  KN=$(grep -a -c -F -e "\"$NEW\"" "$HOME/.claude.json" 2>/dev/null); KNR=$?
  num "$KO"; KO=$N; num "$KN"; KN=$N
  say "~/.claude.json has a record keyed by the OLD path (trust, folder-specific MCP servers): $(yn "$KO")"
  say "~/.claude.json has a record keyed by the NEW path: $(yn "$KN")"
  if [ "$KOR" -ge 2 ] || [ "$KNR" -ge 2 ]; then say "~/.claude.json could not be read fully: yes"; FINDPROB=$((FINDPROB + 1)); else say "~/.claude.json could not be read fully: no"; fi
  CJT=$(grep -a -o -F -e "$OLD" -e "$OLDT" "$HOME/.claude.json" 2>/dev/null | wc -l); num "$CJT"; CJT=$N
  CJK=$(grep -a -o -F -e "\"$OLD\":" "$HOME/.claude.json" 2>/dev/null | wc -l); num "$CJK"; CJK=$N
  if [ "$CJT" -ge "$CJK" ]; then CJO=$((CJT - CJK)); else CJO=0; fi
  say "~/.claude.json mentions of the old path that are NOT the whole-folder record (a server argument, a value, or a subfolder record): $CJO"
  say "(how ~/.claude.json spells these keys is from the docs' own example; a 'no' above is not proof)"
else
  say "~/.claude.json: not present"
fi

# ---------------------------------------------------------------- Step 8: Notesapp
step 8 "Notesapp's vault list and plugins"
OJ="$HOME/Library/Application Support/notesapp/notesapp.json"
if [ -f "$OJ" ]; then
  OO=$(grep -a -o -F -e "$OLD" "$OJ" 2>/dev/null | wc -l); num "$OO"; OO=$N
  ON=$(grep -a -o -F -e "$NEW" "$OJ" 2>/dev/null | wc -l); num "$ON"; ON=$N
  say "Notesapp's vault list file found: yes; old CloudSync copy listed: $(yn "$OO"); new copy listed: $(yn "$ON")"
  say "(Notesapp rewrites this file when it quits; read it with Notesapp quit)"
else
  say "Notesapp's vault list file found: no (check Manage Vaults by eye)"
fi
if [ -d "$NEW/.notesapp/plugins" ]; then
  dcount "$NEW/.notesapp/plugins" -mindepth 1 -maxdepth 1; PL=$FC
  say "community plugin folders in the new vault: $PL"
  if [ -d "$NEW/.notesapp/plugins/notesapp-git" ]; then say "plugin notesapp-git present (it can commit by itself on a timer): yes"; else say "plugin notesapp-git present (it can commit by itself on a timer): no"; fi
else
  say "community plugin folders in the new vault: none (no plugins folder)"
fi

# ---------------------------------------------------------------- Step 9: running programs
step 9 "what is running now"
if command -v pgrep >/dev/null 2>&1; then
  PO=$(pgrep -x Notesapp 2>/dev/null | wc -l); num "$PO"; PO=$N
  PC=$(pgrep -x claude 2>/dev/null | wc -l); num "$PC"; PC=$N
  PD2=$(pgrep -x Claude 2>/dev/null | wc -l); num "$PD2"; PD2=$N
  say "Notesapp running: $(yn "$PO"); a process named claude (Claude Code): $PC; a process named Claude (the app): $PD2"
  say "(a 0 here can also mean the program is named differently on your Mac: this line is a hint, trust Activity Monitor)"
else
  say "pgrep not found: running-program check skipped"
fi

# ---------------------------------------------------------------- Step 10: summary
step 10 "summary (numbers only)"
say "files that mention the exact OLD path, vault side: $V_EX"
say "files that mention the exact OLD path, ~/.claude user files: $U_EX"
say "files or cron lines that mention the exact OLD path, shell/LaunchAgents/cron: $J_EX"
say "files that could not be read: $T_UN"
say "find or read problems reported: $FINDPROB; odd number outputs: $BADNUM"
HOLD=0
if [ "$U_EX" -gt 0 ] || [ "$J_EX" -gt 0 ]; then HOLD=1; fi
if [ "$V_EX" -gt 0 ]; then HOLD=1; fi
if [ "$T_UN" -gt 0 ]; then HOLD=1; fi
say "places NOT scanned (check by hand, Part 4): the Claude app's own folder list, Scheduled tasks, VS Code, Shortcuts, Finder favorites, paths built from pieces inside code"
if [ "$HOLD" -eq 0 ] && [ "$CJO" -gt 0 ]; then
  say "SWITCH GATE: LOOK. The files scanned are clear, but ~/.claude.json mentions the old path outside its folder records ($CJO). Read it by hand (Part 4) before starting Claude Code in the new folder."
elif [ "$HOLD" -eq 0 ]; then
  say "SWITCH GATE: clear for the places scanned (see the list above). This is a text search, not proof."
else
  say "SWITCH GATE: HOLD (something points at the old copy, or a file was unreadable). Don't start Claude Code in the new folder until we have looked together."
fi
say "RESULT: DONE. Nothing was changed, run, or saved."
say "END"
