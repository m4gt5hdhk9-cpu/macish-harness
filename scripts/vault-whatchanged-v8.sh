#!/bin/bash
# vault-whatchanged-v8.sh (change finder: what changed a vault folder in a given time window)
# (not reviewed; do not rely on it before a real-Mac test)
#
# What it is for: finding out what changed the MainVault vault at about 10:17 AM on
# 2026-03-18. Seven folders got a new "modified" time then, but none of the
# files you can see inside them did. This script looks for the usual suspects:
# Claude Code hooks (and what the hook scripts do), Claude sessions and scheduled tasks,
# launchd jobs (including background "bash" and "open" items), cron, Notesapp plugins,
# git, CloudSync itself, the Mac's own log (and whether it still reaches back to 10:17),
# and your scripts under Nbox/Scripts.
#
# What it PRINTS: only counts, yes/no answers, times, hook event names, the macOS
# major version, the time zone, Notesapp plugin IDs from a fixed list, labels of
# launchd jobs that look related or that run bash, open or another script runner,
# paths of scripts under Nbox/Scripts (a folder there is named only if it holds a
# script; otherwise it shows as "name not shown"), and paths of files in Claude's own
# tool folders under ~/.claude (hooks, plugins, logs and similar). Anything elsewhere is
# described only by where it is ("your home folder", "CloudSync Drive") and its ending.
# App names are printed only from a fixed list; other apps show as "an app (name not shown)".
# Any part of a printed path or label that looks like a key is shown as [name hidden].
# It does not print what is inside a file, the names of notes, keys or tokens.
# It never opens a file inside MainVault other than scripts (by their ending); notes and other
# MainVault files are described by their times only. A file whose path has a private-looking
# word (the PRIV list below) is never opened, its name is
# never shown, and any output line holding such a word is withheld.
# Error messages are shown only as a script line number and a fixed kind of error.
# Where the output goes: this Terminal window only. It writes no report file.
# What it CHANGES: nothing. It never writes, deletes, moves or renames a file,
# never runs your scripts or hooks, and runs git only in read-only ways.
# Files and folders that are "CloudSync-only" (not downloaded) are skipped: files are not
# read, folders are not listed or looked inside, symlinks are not followed, and git is
# skipped unless its files are downloaded and no folder in the vault is CloudSync-only.
# Files in CloudSync Drive outside MainVault, in ~/Desktop or ~/Documents (these may be synced to
# CloudSync), in SideVault (any spelling: SideVault, Side Vault, side-vault...), or in any other Notesapp vault
# are never read.
# During long steps a "(still working ...)" line appears about every 5 seconds.
# Anything skipped is counted, and the answer then says INCOMPLETE.
# The Mac's log is checked first (it deletes old entries), then the 7 folders' times,
# before anything lists a folder.
# Reading a file's or folder's flags (stat) is believed not to download it; Apple has
# not said so in writing.
#
# How to run (after review):
#   1. Open Terminal.
#   2. Type:  bash   then a space.
#   3. Drag this file from Finder into the Terminal window, then type a space.
#   4. Drag the MainVault folder into the window.
#   5. Press Return. Read the results in the window. Nothing is saved.
#   The Mac log step can take several minutes. You can keep using the Mac meanwhile.

export LC_ALL=C                                   # use plain byte rules so text tools behave the same everywhere
export GIT_OPTIONAL_LOCKS=0                       # git skips optional steps that need a lock (git docs, git.adoc "GIT_OPTIONAL_LOCKS")
umask 077                                         # if anything were ever created, only you could read it (nothing is)

VAULT="$1"                                        # the MainVault folder you dragged in
WIN_START="2026-03-18 10:10:00"                   # start of the time window we look at (your Mac's local time)
WIN_END="2026-03-18 10:25:00"                     # end of the time window
TIGHT_START="2026-03-18 10:16:00"                 # start of a tight window around 10:17 AM
TIGHT_END="2026-03-18 10:19:00"                   # end of the tight window
OS="$(uname -s 2>/dev/null)"                      # "Darwin" on a Mac; used to pick Mac-only commands

if [ -z "$VAULT" ] || [ ! -d "$VAULT" ]; then     # stop if no folder was given, or it is not a folder
  echo "Please drag the MainVault folder in after the script name, then press Return."   # tell you what to do
  exit 1                                          # leave without doing anything else
fi                                                # end of the check
VAULT="${VAULT%/}"                                # drop a trailing slash so paths join cleanly

# The seven folders whose modified time changed at 10:17, one per line.
# "A:B" means: look for A first, and if it is not there, look for B.
SUSPECTS="Nbox/Scripts
Nbox/Scripts/job-alpha
Nbox/Scripts/job-beta:job-beta
Nbox/Scripts/job-gamma:job-gamma
Nbox/Backups
Nbox/Sweeps
Library/Kit"

# Every hook event name in the Claude Code hooks reference
# (https://code.claude.com/docs/en/hooks, read 2026-03-19). Only names from this fixed list are ever printed.
EVENTS="SessionStart Setup UserPromptSubmit UserPromptExpansion PreSkillShellCommand PreToolUse PermissionRequest PermissionDenied PostToolUse PostToolUseFailure PostToolBatch Notification MessageDisplay SubagentStart SubagentStop TaskCreated TaskCompleted Stop StopFailure Interrupt TeammateIdle InstructionsLoaded ConfigChange CwdChanged DirectoryAdded FileChanged WorktreeCreate WorktreeRemove PreCompact PostCompact PreModelSwitch PostModelSwitch Elicitation ElicitationResult SessionEnd"

# Notesapp community plugin IDs that can write or delete files on their own.
# Only IDs from this fixed list are printed; any other plugin is only counted.
OBS_IDS="notesapp-git templater-notesapp periodic-notes notesapp-local-rest-api mcp-tools smart-connections notesapp-linter auto-note-mover notesapp-shellcommands notesapp-tasks-plugin dataview homepage"

# Program names counted in the Mac's own log (section 10), matched as the start of the program's name.
# Only these names (and "Claude Code" for programs under claude/versions) are ever printed.
LOGPROCS="open|bird|fileproviderd|cloudd|brctl|Notesapp|Notesapp Helper|Claude|Claude Helper|claude|com.apple.Virtualization.VirtualMachine|BackgroundShortcutRunner|osascript|node|git|python3|Python|bash|zsh|sh|cron|launchd|Finder|rsync|cp|mv|rm"   # separated by |

# Shapes of common keys and tokens. Used to hide path parts and as a last safety net.
BAD='sk-[A-Za-z0-9_-]{8,}|sk_(live|test)_|rk_(live|test)_|gh[pousr]_[A-Za-z0-9]{10,}|github_pa[t]_|glpa[t]-|AIza[0-9A-Za-z_-]{20,}|hf_[A-Za-z0-9]{20,}|npm_[A-Za-z0-9]{20,}|xo[x][abprs]-|xapp-|SG\.[A-Za-z0-9_-]{10,}|ya29\.|AKIA[A-Z0-9]{12,}|[Bb]earer[[:space:]]|-----BEGIN|eyJ[A-Za-z0-9_-]{10,}|[A-Za-z0-9+_=]{32,}'

SKIPS=0                                           # how many checks were skipped because files are CloudSync-only

# ---------- small helpers (each one only reads and prints) ----------

NL='
'                                                 # a newline
DEFIFS="$IFS"                                     # the shell's normal word separators (space, tab, newline)
SOH="$(printf '\001')"                             # stands in for a newline inside a file name
lines0() { tr '\n\0' '\001\n'; }                  # NUL-separated names -> one per line (no process substitution: bash 3.2 crashes after a few hundred)

PRIV='wellness|therap|diagnos|medic|journal|diary'   # private-looking words: lines holding them are withheld, files named with them are never opened
say() { printf '%s\n' "$*"; }                     # print one line of our own text
PROG_T=0                                          # when the last progress line was printed (bash's SECONDS clock)
tick() {                                          # WHAT N [M]: print "(still working ...)" if 5 seconds have passed since the last one
  [ $((SECONDS - PROG_T)) -lt 5 ] && return 0
  PROG_T=$SECONDS
  if [ -n "$3" ]; then printf '  (still working: %s %s of %s, %s s so far)\n' "$1" "$2" "$3" "$SECONDS" >&3
  else printf '  (still working: %s %s, %s s so far)\n' "$1" "$2" "$SECONDS" >&3; fi   # fd 3 is the output, even inside $( )
}

yn() { if "$@"; then echo yes; else echo no; fi; } # run a yes/no test and print the answer

clean() {                                         # make a label safe to show
  printf '%s' "$1" | tr -cd 'A-Za-z0-9._/ -' | cut -c1-100   # keep only letters, digits, space and . _ - /, at most 100 characters
}                                                 # end of clean

risky() {                                         # true if one name looks like it could be a key
  local s                                         # a private variable
  s="$(printf '%s' "$1" | tr -d '_-')"            # ignore - and _ so split-up keys still look long
  printf '%s' "$s" | grep -Eq '[A-Za-z0-9]{16,}' && return 0   # 16 or more letters and digits in a row
  printf '%s' "$1" | grep -Eq "$BAD"              # or a known key shape
}                                                 # end of risky

safe_path() {                                     # print a path with any risky part replaced by [name hidden]
  local rest="$1" out="" part                     # private variables
  while [ -n "$rest" ]; do                        # one path part at a time
    part="${rest%%/*}"                            # the next part
    if [ "$part" = "$rest" ]; then rest=""; else rest="${rest#*/}"; fi   # what is left after it
    if risky "$part"; then part="[name hidden]"; else part="$(clean "$part")"; fi   # hide it, or clean it
    out="${out:+$out/}$part"                      # add it to the result
  done                                            # end of the parts loop
  printf '%s' "$out"                              # print the result
}                                                 # end of safe_path

safe_label() {                                    # print a launchd label with any risky dot-separated part replaced by [name hidden]
  local rest="$1" out="" part                     # private variables
  while [ -n "$rest" ]; do                        # one part at a time (labels look like com.company.thing)
    part="${rest%%.*}"                            # the next part
    if [ "$part" = "$rest" ]; then rest=""; else rest="${rest#*.}"; fi   # what is left after it
    if risky "$part"; then part="[name hidden]"; else part="$(clean "$part")"; fi   # hide it, or clean it
    out="${out:+$out.}$part"                      # add it to the result
  done                                            # end of the parts loop
  printf '%s' "$out"                              # print the result
}                                                 # end of safe_label

has_symlink() {                                   # true if any part of a vault path is a shortcut (symlink)
  local rest="$1" cur="$VAULT" part               # private variables
  while [ -n "$rest" ]; do                        # one path part at a time
    part="${rest%%/*}"                            # the next part
    if [ "$part" = "$rest" ]; then rest=""; else rest="${rest#*/}"; fi   # what is left after it
    cur="$cur/$part"                              # the path so far
    [ -L "$cur" ] && return 0                     # a symlink: could point anywhere, so refuse
  done                                            # end of the parts loop
  return 1                                        # no symlinks found
}                                                 # end of has_symlink

is_dataless() {                                   # true if a file is CloudSync-only (not downloaded)
  local fl                                        # a private variable
  [ "$OS" = "Darwin" ] || return 1                # only Macs have this flag
  fl="$(stat -f %f "$1" 2>/dev/null)" || return 1 # read the file's flags number (believed not to download it; not confirmed by Apple)
  case "$fl" in ''|*[!0-9]*) return 1;; esac      # give up if the answer is not a plain number
  [ $(( (fl >> 30) & 1 )) -eq 1 ]                 # SF_DATALESS is 0x40000000, bit 30 (Apple xnu sys/stat.h)
}                                                 # end of is_dataless

can_read() {                                      # true if a file exists, is not a symlink, is readable and is downloaded
  [ ! -L "$1" ] && [ -f "$1" ] && [ -r "$1" ] && ! is_dataless "$1"   # all four must hold (stat checks the link itself, so links are refused)
}                                                 # end of can_read

lc() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }       # the same text in lowercase (so .MD and .md are treated alike)

has_script_ending() {                             # true if a file name ends like a script, in any upper/lower case
  case "$(lc "$1")" in *.sh|*.bash|*.zsh|*.py|*.js|*.mjs|*.cjs|*.ts|*.rb|*.pl) return 0;; esac   # script endings
  return 1                                        # anything else
}                                                 # end of has_script_ending

ancestors_ok() {                                  # true if the vault and every folder on the way to a path are NOT CloudSync-only
  local rest="$1" cur="$VAULT" part               # private variables
  is_dataless "$VAULT" && return 1                # the vault itself is CloudSync-only
  while [ -n "$rest" ]; do                        # one path part at a time
    part="${rest%%/*}"                            # the next part
    if [ "$part" = "$rest" ]; then return 0; fi   # reached the last part: every folder above it was fine
    rest="${rest#*/}"; cur="$cur/$part"           # step one folder down
    [ -L "$cur" ] && return 1                     # a symlink on the way: refuse
    is_dataless "$cur" && return 1                # an CloudSync-only folder on the way: do not look inside it
  done                                            # end of the parts loop
  return 0                                        # nothing in the way
}                                                 # end of ancestors_ok

# walk ROOT [SKIP]: fill WALK (folders safe to list) and WALK_DL (CloudSync-only folders found and NOT listed).
# A folder is listed only after its flags show it is downloaded. Symlinked folders are never entered.
walk() {
  local q d c i=0                                 # private variables
  WALK=(); WALK_DL=0; q=()                        # start empty
  if [ -L "$1" ] || [ ! -d "$1" ]; then return; fi   # nothing to walk
  if is_dataless "$1"; then WALK_DL=1; return; fi # the starting folder itself is CloudSync-only: do not list it
  q=("$1"); PROG_T=$SECONDS                      # folders waiting to be listed; count 5 seconds from here
  while [ "$i" -lt "${#q[@]}" ]; do               # until every waiting folder is done
    d="${q[$i]}"; i=$((i+1))                      # take the next one
    WALK+=("$d")                                  # it is safe to list
    tick "folders listed:" "$i"                   # a sign of life every 5 seconds
    IFS="$NL"; for c in $( { find "$d" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$c" in *"$SOH"*) c="$(printf '%s' "$c" | tr '\001' '\n')";; esac; # each sub-folder (find -type d does not include symlinks)
      [ -n "$2" ] && [ "$c" = "$2" ] && continue  # the folder we were asked to skip (.git)
      if is_dataless "$c"; then WALK_DL=$((WALK_DL+1)); continue; fi   # CloudSync-only: count it, never list it
      q+=("$c")                                   # otherwise list it later
    done; IFS="$DEFIFS"
  done                                            # end of the walk
}                                                 # end of walk

# wcount KIND START END [find tests]: like in_window, but over the safe folders in VDIRS, one level each.
wcount() {
  local k="$1" s="$2" e="$3" d n=0 c       # private variables
  shift 3                                         # what is left are extra find tests
  local j=0 m=${#VDIRS[@]}
  PROG_T=$SECONDS                                 # count 5 seconds from the start of this step
  for d in "${VDIRS[@]}"; do                      # each safe folder
    j=$((j+1)); tick "folder" "$j" "$m"           # a sign of life every 5 seconds
    c="$(find "$d" -mindepth 1 -maxdepth 1 "$@" -newer"${k}"t "$s" ! -newer"${k}"t "$e" -print0 2>/dev/null | count0)"   # its direct items that match
    n=$((n + c))                                  # add them up
  done                                            # end of the folder loop
  echo "$n"                                       # print the total
}                                                 # end of wcount

# vfiles PREFIX [find tests]: print (NUL-separated) files directly inside safe folders under PREFIX.
vfiles() {
  local pre="$1" d                                # private variables
  shift                                           # what is left are extra find tests
  local j=0 m=${#VDIRS[@]}
  PROG_T=$SECONDS                                 # count 5 seconds from the start of this step
  for d in "${VDIRS[@]}"; do                      # each safe folder
    j=$((j+1)); tick "folder" "$j" "$m"           # a sign of life every 5 seconds
    case "$d/" in "$pre"/*) find "$d" -mindepth 1 -maxdepth 1 -type f "$@" -print0 2>/dev/null;; esac   # only those under PREFIX
  done                                            # end of the folder loop
}                                                 # end of vfiles

is_script() {                                     # true if a file is a script: by its ending, or a first line starting with #!
  [ -L "$1" ] && return 1                         # never a symlink
  has_script_ending "$1" && return 0              # a script ending (any case)
  case "$(lc "$1")" in                            # look at the file name's ending, ignoring upper/lower case
    *.md|*.markdown|*.txt|*.canvas|*.json|*.base|*.pdf|*.png|*.jpg|*.jpeg) return 1;;   # notes and data are never scripts
  esac                                            # end of the ending check
  in_vault "$1" && return 1                       # inside MainVault only a script ending counts: no MainVault file is ever opened to check
  private_path "$1" && return 1                   # never open a file with a private-looking name
  can_read "$1" || return 1                       # cannot look inside (CloudSync-only or blocked): not counted
  [ "$(head -c 2 "$1" 2>/dev/null)" = "#!" ]      # read only the first 2 characters, never printed
}                                                 # end of is_script

count0() { tr -cd '\0' | wc -c | tr -d ' '; }     # count names that find printed with -print0 (safe for odd names)

# in_window DIR KIND START END [more find tests]: count items under DIR whose time KIND
# (m = modified, c = status changed, B = created) falls between START and END.
in_window() {
  local d="$1" k="$2" s="$3" e="$4"               # private copies of the four inputs
  shift 4                                         # what is left are extra find tests
  find "$d" "$@" -newer"${k}"t "$s" ! -newer"${k}"t "$e" -print0 2>/dev/null | count0   # list matches by name, but only count them
}                                                 # end of in_window

dataless_in_window() {                            # count items directly in a folder that changed status in the window AND are CloudSync-only now
  local n=0 x                                     # private variables
  [ "$OS" = "Darwin" ] || { echo "n/a"; return; } # only Macs have the flag
  IFS="$NL"; for x in $( { find "$1" -mindepth 1 -maxdepth 1 -newerct "$WIN_START" ! -newerct "$WIN_END" -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$x" in *"$SOH"*) x="$(printf '%s' "$x" | tr '\001' '\n')";; esac; is_dataless "$x" && n=$((n+1)); done; IFS="$DEFIFS"   # check each one
  echo "$n"                                       # print the count
}                                                 # end of dataless_in_window

birth_ok() {                                      # true if this disk can report creation times to find
  find "$1" -maxdepth 0 -newerBt "1970-01-02" -print >/dev/null 2>&1   # a test search whose result is thrown away
}                                                 # end of birth_ok

to_epoch() {                                      # turn "YYYY-MM-DD HH:MM:SS" (local time) into seconds since 1970
  if [ "$OS" = "Darwin" ]; then                   # on a Mac:
    date -j -f "%Y-%m-%d %H:%M:%S" "$1" +%s 2>/dev/null   # BSD date; -j means "do not set the clock" (Apple date.1)
  else                                            # anywhere else (only when testing on Linux):
    date -d "$1" +%s 2>/dev/null                  # GNU date
  fi                                              # end of the choice
}                                                 # end of to_epoch

epoch_to_local() {                                # seconds since 1970 -> "YYYY-MM-DD HH:MM" in local time
  if [ "$OS" = "Darwin" ]; then date -r "$1" "+%Y-%m-%d %H:%M" 2>/dev/null   # BSD date: -r takes seconds (Apple date.1)
  else date -d "@$1" "+%Y-%m-%d %H:%M" 2>/dev/null; fi                       # GNU date (testing only)
}                                                 # end of epoch_to_local

utc_minutes() {                                   # print one "YYYY-MM-DDTHH:MM" (UTC) for each minute between two epoch times
  awk -v s="$1" -v e="$2" '
    function civil(t,  z, era, doe, yoe, y, doy, mp, d, m, sec) {   # seconds -> UTC date and time, by plain arithmetic
      z = int(t / 86400); sec = t - z * 86400; z += 719468         # whole days, and seconds into the day
      era = int(z / 146097); doe = z - era * 146097                 # 400-year cycles
      yoe = int((doe - int(doe / 1460) + int(doe / 36524) - int(doe / 146096)) / 365)   # year within the cycle
      y = yoe + era * 400; doy = doe - (365 * yoe + int(yoe / 4) - int(yoe / 100))      # year, and day within the year
      mp = int((5 * doy + 2) / 153); d = doy - int((153 * mp + 2) / 5) + 1               # month (from March) and day
      if (mp < 10) m = mp + 3; else m = mp - 9                       # month from January
      if (m <= 2) y++                                                # January and February belong to the next year
      return sprintf("%04d-%02d-%02dT%02d:%02d", y, m, d, int(sec / 3600), int((sec % 3600) / 60))
    }
    BEGIN { if (s == "" || e == "") exit; for (t = s; t <= e; t += 60) print civil(t) }'   # one line per minute
}                                                 # end of utc_minutes

mtime_of() {                                      # print an item's modified time as YYYY-MM-DD HH:MM:SS
  if [ "$OS" = "Darwin" ]; then                   # on a Mac:
    stat -f %Sm -t "%Y-%m-%d %H:%M:%S" "$1" 2>/dev/null   # BSD stat reads the time; it changes nothing (Apple stat.1)
  else                                            # anywhere else (only when testing on Linux):
    date -r "$1" "+%Y-%m-%d %H:%M:%S" 2>/dev/null # GNU date reads the file's time
  fi                                              # end of the choice
}                                                 # end of mtime_of

# hooks_block FILE: hand back (to a variable, never the screen) only the
# "hooks": { ... } part of a JSON settings file, by counting braces outside of quotes.
hooks_block() {
  awk '
    { s = s $0 "\n" }                             # gather the whole file into one string (kept in memory)
    END {
      n = length(s); from = 1; j = 0              # n = length; from = where to search next; j = start of the block
      while (1) {                                 # look at each place the word "hooks" appears in quotes
        i = index(substr(s, from), "\"hooks\"")   # next "hooks" from here on
        if (i == 0) exit                          # none left: hand back nothing
        k = from + i - 1 + 7                      # the character just after "hooks"
        while (k <= n && index(" \t\r\n", substr(s, k, 1))) k++   # skip spaces
        if (substr(s, k, 1) == ":") {             # a colon means it is a key, not just a value
          k++                                     # step past the colon
          while (k <= n && index(" \t\r\n", substr(s, k, 1))) k++ # skip spaces
          if (substr(s, k, 1) == "{") { j = k; break }            # its value is an object: this is the hooks block
        }
        from = from + i                           # otherwise keep looking further on
      }
      depth = 0; q = 0; esc = 0; out = ""         # depth of braces; inside quotes?; after a backslash?; the block
      for (; j <= n; j++) {                       # walk forward one character at a time
        c = substr(s, j, 1); out = out c          # keep the character
        if (q) { if (esc) esc = 0; else if (c == "\\") esc = 1; else if (c == "\"") q = 0; continue }   # inside quotes, braces do not count
        if (c == "\"") q = 1                      # a quote starts a string
        else if (c == "{") depth++                # one level deeper
        else if (c == "}") { depth--; if (depth == 0) break }     # back to the start: the block is complete
      }
      printf "%s", out                            # hand the block back to the script, not the screen
    }' "$1" 2>/dev/null
}                                                 # end of hooks_block

# events_in: read hook text from a pipe and print the known event names it contains.
events_in() {
  local t found ev                                # private variables
  t="$(tr -d '\000')"                             # hold the text in memory only (never printed)
  found=""                                        # start with none found
  for ev in $EVENTS; do                           # check each known event name
    if printf '%s' "$t" | grep -Eq "\"$ev\"[[:space:]]*:"; then found="$found $ev"   # JSON form:  "Stop": ...
    elif printf '%s' "$t" | grep -Eq "^[[:space:]]+$ev:"; then found="$found $ev"; fi   # YAML form:    Stop:
  done                                            # end of the event loop
  if [ -n "$found" ]; then echo "${found# }"; else echo "(none)"; fi   # print the fixed names, or (none)
}                                                 # end of events_in

# script_refs: read text from a pipe and print paths under Nbox/Scripts that it
# mentions AND that really exist in this vault as a folder or a script (never a note,
# never through a symlink). Nothing else from the text is printed.
script_refs() {
  local p                                         # a private variable
  grep -Eo 'Nbox/Scripts/[A-Za-z0-9._/-]+' 2>/dev/null | sort -u | while IFS= read -r p; do   # each distinct Nbox/Scripts path
    case "$p" in *..*|*//*) continue;; esac       # refuse anything that could climb out of Nbox/Scripts
    p="${p%/}"                                    # drop a trailing slash
    has_symlink "$p" && continue                  # refuse paths that go through a shortcut (symlink)
    ancestors_ok "$p" || continue                 # never look inside an CloudSync-only folder
    if [ -f "$VAULT/$p" ] && is_script "$VAULT/$p"; then   # a real script
      echo "      script referenced (this path exists in the vault): $(safe_path "$p")"   # printed with risky parts hidden
    elif [ -d "$VAULT/$p" ]; then                 # a real folder: name it only if it holds a script
      if ! is_dataless "$VAULT/$p" && find "$VAULT/$p" -mindepth 1 -maxdepth 1 -type f -print0 2>/dev/null | { s=no; while IFS= read -r -d '' x; do has_script_ending "$x" && s=yes; done; [ "$s" = yes ]; }; then
        echo "      script folder referenced (this path exists in the vault): $(safe_path "$p")"   # printed with risky parts hidden
      else                                        # no script directly inside (or CloudSync-only)
        echo "      a folder under Nbox/Scripts is referenced (name not shown: it holds no scripts, or is CloudSync-only)"
      fi                                          # end of the folder check
    fi                                            # end of the check
  done                                            # end of the path loop
}                                                 # end of script_refs

# count_type TYPE: count hook handlers of one type ("type": "command" and so on) in text from a pipe.
count_type() { grep -Eo "\"type\"[[:space:]]*:[[:space:]]*\"$1\"" | wc -l | tr -d ' '; }

# hook_summary LABEL FILE: a short block about one settings or hooks file.
hook_summary() {
  local label="$1" f="$2" blk                     # private copies of the inputs
  case "$f" in "$VAULT"/*) if ! ancestors_ok "${f#"$VAULT"/}"; then say "  $label: a folder above it is CloudSync-only or a symlink, not looked in"; return; fi;; esac   # never look through those
  if [ -L "$f" ]; then say "  $label: is a symlink, not followed"; return; fi          # a shortcut could point at an CloudSync-only file
  if [ ! -e "$f" ]; then say "  $label: not present"; return; fi                       # no such file
  if is_dataless "$f"; then SKIPS=$((SKIPS+1)); say "  $label: present, CloudSync-only, SKIPPED (not downloaded)"; return; fi   # do not make CloudSync download it
  if [ ! -r "$f" ]; then say "  $label: present, not readable"; return; fi             # no permission to read
  blk="$(hooks_block "$f")"                       # the hooks part, kept in memory only
  if [ -z "$blk" ]; then                          # no hooks block found
    say "  $label: present, hooks defined: no"    # say so
  else                                            # a hooks block was found
    say "  $label: present, hooks defined: yes"   # say so
    say "      events: $(printf '%s' "$blk" | events_in)"   # the event names, from the fixed list only
    say "      handlers: command=$(printf '%s' "$blk" | count_type command) prompt=$(printf '%s' "$blk" | count_type prompt) agent=$(printf '%s' "$blk" | count_type agent) http=$(printf '%s' "$blk" | count_type http) mcp_tool=$(printf '%s' "$blk" | count_type mcp_tool)"   # how many of each kind
    printf '%s' "$blk" | script_refs              # which Nbox/Scripts files the hooks point to
  fi                                              # end of the choice
  say "      disableAllHooks set to true: $(yn grep -Eq '"disableAllHooks"[[:space:]]*:[[:space:]]*true' "$f")"   # are hooks switched off?
}                                                 # end of hook_summary

# frontmatter FILE: hand back (to a variable) the top "---" block of a Markdown file.
frontmatter() {
  awk 'NR==1 && $0 != "---" { exit } NR==1 { next } $0 == "---" { exit } { print }' "$1" 2>/dev/null   # lines between the first two --- lines
}                                                 # end of frontmatter

# ---------- v5 helpers: hook scripts, launchd programs, log files (each one only reads and prints) ----------

ICL1="$HOME/Library/Mobile Documents"            # CloudSync Drive's real folder (Notesapp's CloudSync folder is inside it)
ICL2="$HOME/Library/CloudStorage"                 # other cloud drives (Google Drive, Dropbox and so on)
FOLDER_WORDS="Backups|Sweeps|Library/Kit|job-beta|job-gamma|job-alpha|Nbox/Scripts"   # the seven folders' names, as fixed words
APPS_OK="Notesapp|Claude|Terminal|iTerm|Finder|Safari|Google Chrome|Notes|Reminders|Calendar|Mail|Messages|Visual Studio Code|Shortcuts|Script Editor|Automator"   # app names that may be printed
DONE_LIST="
"                                                 # paths already reported (so each is described once)

in_vault()  { case "$1" in "$VAULT"|"$VAULT"/*) return 0;; esac; return 1; }   # true if a path is MainVault or inside it

tool_name_ok() {                                  # true if a file name in Claude's tool folders is safe to show
  printf '%s' "$1" | grep -Eq "$BAD" && return 1  # a known key shape: hide
  printf '%s' "$1" | tr -d '_.-' | grep -Eq '[A-Za-z0-9]{16,}' || return 0   # no long run of letters and digits: show
  printf '%s' "$1" | tr -d '_.-' | grep -Eq '[0-9]' && return 1   # a long run that mixes in digits looks like a key: hide
  return 0                                        # a long run of letters only (like notesappskillgate): show
}                                                 # end of tool_name_ok

tool_path() {                                     # a path inside ~/.claude, each part shown only if tool_name_ok
  local rest="$1" out="" part                     # private variables
  while [ -n "$rest" ]; do
    part="${rest%%/*}"; if [ "$part" = "$rest" ]; then rest=""; else rest="${rest#*/}"; fi
    if tool_name_ok "$part"; then part="$(clean "$part")"; else part="[name hidden]"; fi
    out="${out:+$out/}$part"
  done
  printf '%s' "$out"
}                                                 # end of tool_path

norm_path() {                                     # remove "." and "folder/.." parts from an absolute path (text only; nothing is looked up)
  local rest="${1#/}" out="" part                 # private variables
  while [ -n "$rest" ]; do
    part="${rest%%/*}"; if [ "$part" = "$rest" ]; then rest=""; else rest="${rest#*/}"; fi
    case "$part" in ''|.) ;; ..) out="${out%/*}";; *) out="$out/$part";; esac
  done
  printf '%s' "${out:-/}"
}                                                 # end of norm_path
in_cloudsync() { case "$1" in "$ICL1"/*|"$ICL2"/*) return 0;; esac; return 1; }   # true if a path is in CloudSync Drive or another cloud drive
is_sidevault() { printf '%s' "$1" | grep -Eqi 'side[ _.-]*vault'; }   # true if a path names SideVault in any spelling (SideVault, Side Vault, side-vault, Side_Vault...): never looked at
in_synced_home() { case "$1" in "$HOME/Desktop"|"$HOME/Desktop"/*|"$HOME/Documents"|"$HOME/Documents"/*) return 0;; esac; return 1; }   # Desktop and Documents may be synced to CloudSync: never looked at
private_path() { printf '%s' "$1" | grep -Eqi "$PRIV"; }   # true if a path has a private-looking word (see PRIV): never opened, name never shown

other_vault() {                                   # true if a folder above a home-folder path holds .notesapp and is not MainVault
  local d="${1%/*}"                               # start with the folder holding it
  while [ -n "$d" ] && [ "$d" != "$HOME" ] && [ "$d" != "/" ]; do   # climb up to the home folder
    [ "$d" != "$VAULT" ] && [ -d "$d/.notesapp" ] && return 0   # another Notesapp vault: refuse (a single look-up, nothing listed)
    d="${d%/*}"                                   # one folder up
  done                                            # end of the climb
  return 1                                        # not inside another vault
}                                                 # end of other_vault

home_symlink() {                                  # true if any folder between the home folder and a path is a symlink
  local rest d="$HOME" part                       # private variables
  case "$1" in "$HOME"/*) rest="${1#"$HOME"/}";; *) return 1;; esac   # only paths inside the home folder are checked
  while [ -n "$rest" ]; do                        # one part at a time
    part="${rest%%/*}"                            # the next part
    if [ "$part" = "$rest" ]; then return 1; fi   # reached the file itself (checked separately)
    rest="${rest#*/}"; d="$d/$part"               # one folder down
    [ -L "$d" ] && return 0                       # a symlink on the way
  done                                            # end of the parts loop
  return 1                                        # none found
}                                                 # end of home_symlink

loc_of() {                                        # where a path is, in fixed words only
  if is_sidevault "$1"; then echo "SideVault"; return; fi
  if in_vault "$1"; then echo "MainVault"; return; fi
  if in_cloudsync "$1"; then echo "CloudSync Drive or another cloud drive (outside MainVault)"; return; fi
  if in_synced_home "$1"; then echo "Desktop or Documents"; return; fi
  case "$1" in
    "$HOME/.claude"/*) echo "~/.claude";;
    "$HOME"/*) echo "your home folder";;
    /tmp/*|/private/tmp/*|/var/folders/*|/private/var/fold[e]rs/*) echo "a temporary folder";;
    *) echo "a system or app folder";;
  esac
}                                                 # end of loc_of

suspect_of() {                                    # which of the 7 folders a MainVault path is inside (fixed text), if any
  local r="${1#"$VAULT"/}" s                      # the path inside the vault
  for s in "Nbox/Scripts/job-alpha" "Nbox/Scripts/job-beta" "Nbox/Scripts/job-gamma" "Nbox/Sweeps" "Nbox/Backups" "Library/Kit" "job-beta" "job-gamma" "Nbox/Scripts"; do   # most specific first
    case "$r" in "$s"/*|"$s") echo "$s"; return;; esac
  done
  echo ""                                         # none of them
}                                                 # end of suspect_of

show_name() {                                     # a safe way to name a file in the output
  local p="$1" r e s first                        # private variables
  if private_path "$p"; then printf 'a file in %s (name not shown: private-looking)' "$(loc_of "$p")"; return; fi
  if in_vault "$p"; then                          # inside MainVault
    r="${p#"$VAULT"/}"
    case "$r" in Nbox/Scripts/*) if has_script_ending "$p"; then printf '%s' "$(safe_path "$r")"; return; fi;; esac   # scripts under Nbox/Scripts, as in v4
    s="$(suspect_of "$p")"
    if [ -n "$s" ]; then printf 'a file or folder in MainVault/%s (name not shown)' "$s"; else printf 'a file or folder in MainVault (name not shown)'; fi
    return
  fi
  case "$p" in "$HOME/.claude"/*)                 # inside ~/.claude: tool folders are named, nothing else
    r="${p#"$HOME/.claude/"}"; first="${r%%/*}"
    if [ "$first" = plugins ]; then e="none"; case "${p##*/}" in *.*) e="$(clean "$(lc "${p##*.}")" | cut -c1-8)";; esac; printf 'a file in a Claude plugin (name not shown; ending: %s)' "$e"; return; fi   # plugin names are not shown (as in v4)
    case "$first" in hooks|logs|state|debug|scripts|bin|skills|agents|commands|output-styles|statusline|cache|data|tmp) printf '~/.claude/%s' "$(tool_path "$r")"; return;; esac
    if [ "$first" = "$r" ]; then printf '~/.claude/%s' "$(tool_path "$r")"; return; fi   # a file directly in ~/.claude
    printf 'a file in ~/.claude (name not shown)'; return;;
  esac
  e="none"; case "${p##*/}" in *.*) e="$(clean "$(lc "${p##*.}")" | cut -c1-8)";; esac   # the ending only
  printf 'a file in %s (name not shown; ending: %s)' "$(loc_of "$p")" "$e"
}                                                 # end of show_name

GATE_MSG=""                                       # why path_gate refused a path
path_gate() {                                     # true if a file may be read under the rules above; otherwise GATE_MSG says why
  local p="$1" r                                  # private variables
  GATE_MSG=""
  if is_sidevault "$p"; then GATE_MSG="in SideVault: not looked at"; return 1; fi
  if in_vault "$p"; then                          # inside MainVault: the v4 rules
    r="${p#"$VAULT"/}"
    if has_symlink "$r"; then GATE_MSG="goes through a symlink in MainVault: not followed"; return 1; fi
    if ! ancestors_ok "$r"; then GATE_MSG="a folder above it in MainVault is CloudSync-only: not looked at (INCOMPLETE)"; SKIPS=$((SKIPS+1)); return 1; fi
    if [ ! -e "$p" ]; then GATE_MSG="not found now"; return 1; fi
    if is_dataless "$p"; then GATE_MSG="CloudSync-only: not read (INCOMPLETE)"; SKIPS=$((SKIPS+1)); return 1; fi
  else
    if in_cloudsync "$p"; then GATE_MSG="in CloudSync Drive or another cloud drive outside MainVault: not looked at"; return 1; fi
    if in_synced_home "$p"; then GATE_MSG="in Desktop or Documents (these may be synced to CloudSync): not looked at"; return 1; fi
    if home_symlink "$p"; then GATE_MSG="goes through a symlinked folder: not followed"; return 1; fi
    case "$p" in "$HOME"/*) if other_vault "$p"; then GATE_MSG="inside another Notesapp vault: not looked at"; return 1; fi;; esac
    if [ ! -e "$p" ] && [ ! -L "$p" ]; then GATE_MSG="not found now"; return 1; fi
    if is_dataless "$p"; then GATE_MSG="not downloaded (cloud-only): not read"; return 1; fi
  fi
  if [ -L "$p" ]; then GATE_MSG="is a symlink: not followed (it points into: $(link_loc "$p"))"; return 1; fi
  if [ -d "$p" ]; then return 0; fi               # folders are fine to look at once these checks pass
  if [ ! -f "$p" ] || [ ! -r "$p" ]; then GATE_MSG="not a readable file"; return 1; fi
  if private_path "$p"; then SKIPS=$((SKIPS+1)); GATE_MSG="has a private-looking name: not opened (INCOMPLETE) (last written: $(mtime_of "$p"))"; return 1; fi
  return 0
}                                                 # end of path_gate

link_loc() {                                      # where a symlink points, in fixed words (the link is read, the target is not opened)
  local t                                         # a private variable
  t="$(readlink "$1" 2>/dev/null)"                # the link's own text
  case "$t" in /*) ;; *) t="${1%/*}/$t";; esac    # a relative link starts from the link's folder
  loc_of "$(norm_path "$t")"                      # fixed words only
}                                                 # end of link_loc

lang_of() {                                       # the kind of script: shell, python, js or other
  local f="$1" first                              # private variables
  case "$(lc "$f")" in *.sh|*.bash|*.zsh) echo shell; return;; *.py) echo python; return;; *.js|*.mjs|*.cjs|*.ts) echo js; return;; esac
  first="$(head -c 100 "$f" 2>/dev/null | head -1)"   # the first line only, kept in memory
  case "$first" in '#!'*python*) echo python;; '#!'*node*) echo js;; '#!'*sh*) echo shell;; *) echo other;; esac
}                                                 # end of lang_of

has() { printf '%s' "$T" | grep -Eq -- "$1"; }    # true if the text in T (memory only) matches a pattern
yes_if() { if has "$1"; then echo yes; else echo no; fi; }   # yes/no for a pattern

# The text patterns below are rough. They can say yes when a script only mentions something, and they
# can miss writes done in unusual ways. They never print the text they look at.
P_WR_SH='(^|[^=<>0-9-])>>?[[:space:]]*["$~/A-Za-z0-9_.{]|(^|[[:space:];|&(])(tee|touch|cp|mkdir|install|rsync|ditto|ln|dd)[[:space:]]|sed[[:space:]]+-i'
P_WR_PY=',[[:space:]]*["'"'"'][rbt]*[wxa][rbt+]*["'"'"'][[:space:]]*[,)]|open\([^,)]*,[[:space:]]*(mode[[:space:]]*=[[:space:]]*)?["'"'"'][rbt]*[wxa+][rwxabt+]*["'"'"']|\.open\([[:space:]]*(mode[[:space:]]*=[[:space:]]*)?["'"'"'][rbt]*[wxa+]|write_text\(|write_bytes\(|\.touch\(|makedirs\(|\.mkdir\(|shutil\.(copy|copyfile|copy2|copytree)|FileHandler|filename[[:space:]]*=|NamedTemporaryFile|mkstemp|mkdtemp|sqlite3\.connect'
P_WR_JS='writeFile|appendFile|mkdirSync|fs\.mkdir|createWriteStream|copyFile|cpSync'
P_MV='(^|[[:space:];|&(])mv[[:space:]]|os\.rename|os\.replace|shutil\.move|\.rename\(|renameSync|fs\.rename'
P_DEL='(^|[[:space:];|&(])(rm|rmdir|unlink|trash|srm)[[:space:]]|rmtree|os\.remove|os\.unlink|\.unlink\(|unlinkSync|fs\.rm|rmSync|send2trash|-delete([[:space:]]|$)|git[[:space:]]+(rm|clean)'
P_GIT='(^|[^A-Za-z0-9_./-])git[[:space:]]+[-a-z]|["'"'"']git["'"'"']'
P_GITW='git[[:space:]]+(-C[[:space:]]+[^[:space:]]+[[:space:]]+)?(add|commit|push|pull|checkout|switch|reset|stash|clean|rm|mv|merge|rebase|restore|fetch|gc)([[:space:]]|$)|["'"'"']git["'"'"'][[:space:]]*,[[:space:]]*(["'"'"']-C["'"'"'][[:space:]]*,[^,]*,[[:space:]]*)?["'"'"'](add|commit|push|pull|checkout|switch|reset|stash|clean|rm|mv|merge|rebase|restore|fetch|gc)["'"'"']'
P_RUN='subprocess|os\.system|os\.popen|os\.exec|Popen|child_process|execSync|spawnSync|(^|[[:space:];|&(])(bash|sh|zsh|python3?|node|osascript|source|exec)[[:space:]]'
P_NET='curl|wget|requests\.|urllib|http\.client|fetch\(|https?://'
P_NBOX='MainVault'
P_ICL='Mobile Documents|Mobile\\ Documents|CloudSync~md~notesapp|com~apple~CloudDocs|CloudStorage|CloudSync'
P_OBS='[Nn]otesapp'
P_QUILL='[Ss][Ii][Dd][Ee][Vv][Aa][Uu][Ll][Tt]'
P_PROJ='CLAUDE_PROJECT_DIR|["'"'"']cwd["'"'"']|\.cwd|getcwd|process\.cwd|Path\.cwd|\$PWD|\$\{PWD\}'

clean_redir() {                                   # drop harmless redirections (to /dev/null, or 2>&1) so they don't count as writing
  sed 's#[0-9]*>>*[[:space:]]*/dev/null##g; s#&>[[:space:]]*/dev/null##g; s#[0-9]*>&[0-9-]##g'
}                                                 # end of clean_redir

flags_say() {                                     # IND LANG : print yes/no lines about the text in T (memory only)
  local ind="$1" lg="$2" wr=no hits w                # private variables
  case "$lg" in
    shell) has "$P_WR_SH" && wr=yes;;
    python) has "$P_WR_PY" && wr=yes;;
    js) has "$P_WR_JS" && wr=yes;;
    *) { has "$P_WR_SH" || has "$P_WR_PY" || has "$P_WR_JS"; } && wr=yes;;
  esac
  say "${ind}what it does (rough text match): writes or creates files: $wr; moves/renames: $(yes_if "$P_MV"); deletes: $(yes_if "$P_DEL"); runs git: $(yes_if "$P_GIT") (git commands that change things: $(yes_if "$P_GITW")); starts other programs: $(yes_if "$P_RUN"); uses the network: $(yes_if "$P_NET")"
  say "${ind}mentions: MainVault: $(yes_if "$P_NBOX"); CloudSync Drive: $(yes_if "$P_ICL"); Notesapp: $(yes_if "$P_OBS"); SideVault: $(yes_if "$P_QUILL"); the Claude session's folder (cwd or CLAUDE_PROJECT_DIR): $(yes_if "$P_PROJ")"
  hits=""; local IFS='|'                          # which of the 7 folder names it mentions (fixed words)
  for w in $FOLDER_WORDS; do printf '%s' "$T" | grep -qF -- "$w" && hits="$hits, $w"; done
  unset IFS
  if [ -n "$hits" ]; then say "${ind}mentions any of the 7 folder names: yes:${hits#,}"; else say "${ind}mentions any of the 7 folder names: no"; fi
  if has "$P_OBS"; then                           # Notesapp skill names, old style and plugin style (names are never printed)
    say "${ind}names Notesapp skills with the plugin prefix (notesapp:...): $(yes_if 'notesapp:[a-z]'); without it (for example notesapp-markdown, json-canvas): $(yes_if '(^|[^:a-z-])(notesapp-markdown|notesapp-bases|notesapp-cli|notesapp-headless|json-canvas|defuddle|knap)([^a-z-]|$)')"
  fi
  say "${ind}holds text shaped like a key or token (not shown): $(yes_if "$BAD")"
}                                                 # end of flags_say

# refs_in: print (to the script, never the screen) the paths that the text in T names. One per line.
refs_in() {
  {
    printf '%s' "$T" | grep -Eo "\"[^\"]{1,255}\"|'[^']{1,255}'" | sed "s/^[\"']//; s/[\"']\$//"   # quoted strings
    printf '%s' "$T" | grep -Eo '(~|\$HOME|\$\{HOME\}|\$CLAUDE_PROJECT_DIR|\$\{CLAUDE_PROJECT_DIR\}|\$CLAUDE_PLUGIN_ROOT|\$\{CLAUDE_PLUGIN_ROOT\})?/[^"'"'"'`[:space:];|&<>(){}*?]+'   # unquoted paths
  } | while IFS= read -r x; do
    case "$x" in *'
'*|*://*|*'*'*) continue;; esac              # skip URLs and patterns
    case "$x" in */*|*.sh|*.py|*.js|*.mjs|*.cjs|*.ts|*.log|*.jsonl|*.json|*.txt|*.md|*.csv|*.db|*.sqlite|*.state|*.lock) printf '%s\n' "$x";; esac
  done | sort -u
}                                                 # end of refs_in

expand_path() {                                   # TOKEN [PLUGIN_ROOT]: turn ~, $HOME and the Claude variables into a full path ("" if it can't)
  local t="$1" root="$2"                          # private copies
  case "$t" in
    "~/"*) t="$HOME/${t#"~/"}";;
    '$HOME/'*) t="$HOME/${t#'$HOME/'}";;
    '${HOME}/'*) t="$HOME/${t#'${HOME}/'}";;
    '$CLAUDE_PROJECT_DIR/'*|'${CLAUDE_PROJECT_DIR}/'*) t="PROJ:${t#*/}";;
    '$CLAUDE_PLUGIN_ROOT/'*|'${CLAUDE_PLUGIN_ROOT}/'*) if [ -n "$root" ]; then t="$root/${t#*/}"; else t=""; fi;;
    /*) ;;
    *'$'*|*'{'*) t="";;                           # built from other variables: can't tell where
    *) t="REL:$t";;                               # a relative path
  esac
  case "$t" in *'$'*) t="";; esac                 # still holds a variable: can't tell
  printf '%s' "$t"
}                                                 # end of expand_path

resolve_rel() {                                   # REL-PATH: the first place a relative path exists (session folder = MainVault, then ~/.claude/hooks, ~/.claude, home)
  local r="$1" c                                  # private variables
  case "$r" in *..*) return;; esac                # never climb out of a folder
  for c in "$VAULT/$r" "$HOME/.claude/hooks/$r" "$HOME/.claude/$r" "$HOME/$r"; do
    if in_vault "$c"; then ancestors_ok "${c#"$VAULT"/}" || continue; has_symlink "${c#"$VAULT"/}" && continue; fi   # never through CloudSync-only or symlinked vault folders
    if [ -e "$c" ] || [ -L "$c" ]; then printf '%s' "$c"; return; fi
  done
}                                                 # end of resolve_rel

file_times() {                                    # FILE IND: when a data file was written, and how many of its lines carry a date near 10:17 (counts only)
  local f="$1" ind="$2" big                        # private variables
  say "${ind}last written: $(mtime_of "$f"); last written between 10:10 and 10:25 AM on Mar 18: $(yn test "$(in_window "$f" m "$WIN_START" "$WIN_END" -maxdepth 0)" -gt 0)"
  big="$(find "$f" -maxdepth 0 -size +100000k -print 2>/dev/null)"   # over about 100 MB?
  if [ -n "$big" ]; then say "${ind}too big to count lines (over 100 MB)"; return; fi
  awk -v ts="$TS_E" -v te="$TE_E" -v ws="$WS_E" -v we="$WE_E" -v ds="$DS_E" -v de="$DE_E" '
    { tot++; d = 0; t = 0; w = 0
      if (index($0, "2026-03-18")) d = 1
      if ($0 ~ /2026-03-18[T ]10:1[6-9]/ || $0 ~ /Mar[ ]+18[ ,]+(2026[ ]+)?10:1[6-9]/) { tl++; t = 1 }   # local-time form
      if ($0 ~ /2026-03-18[T ]16:1[6-9]/) { tu++; t = 1 }   # UTC form
      if ($0 ~ /2026-03-18[T ]10:(1[0-9]|2[0-5])/ || $0 ~ /2026-03-18[T ]16:(1[0-9]|2[0-5])/) w = 1
      n = split($0, a, /[^0-9]+/)                 # every run of digits, to find seconds-since-1970 stamps
      for (i = 1; i <= n; i++) {
        L = length(a[i]); if (L == 13) v = int(substr(a[i], 1, 10)) + 0; else if (L == 10) v = a[i] + 0; else continue
        if (v >= ds && v < de) d = 1
        if (v >= ws && v <= we) w = 1
        if (v >= ts && v <= te && !t) { te_n++; t = 1 } }
      if (d) dl++; if (w) wl++ }
    END { printf "%d %d %d %d %d %d\n", tot, dl, tl, tu, te_n, wl }' "$f" 2>/dev/null | {
      read -r tot dl tl tu tn wl
      say "${ind}lines: ${tot:-0}; lines dated Mar 18: ${dl:-0}; dated 10:16-10:19 AM: local-time form ${tl:-0}, UTC form ${tu:-0}, seconds form ${tn:-0}; dated 10:10-10:25 AM (any form): ${wl:-0}"
    }
}                                                 # end of file_times

dir_times() {                                     # DIR IND: a folder's time, and how many files directly inside were written on Mar 18 and near 10:17
  local d="$1" ind="$2"                           # private variables
  say "${ind}folder last changed: $(mtime_of "$d"); files directly inside: $(find "$d" -mindepth 1 -maxdepth 1 -type f -print0 2>/dev/null | count0); last written on Mar 18: $(in_window "$d" m "2026-03-18 00:00:00" "2026-03-18 23:59:59" -mindepth 1 -maxdepth 1 -type f); last written 10:10-10:25 AM: $(in_window "$d" m "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1 -type f)"
}                                                 # end of dir_times

seen() {                                          # true if a path was already reported; otherwise remember it
  case "$DONE_LIST" in *"
$1
"*) return 0;; esac
  DONE_LIST="$DONE_LIST$1
"
  return 1
}                                                 # end of seen

report_refs() {                                   # IND DEPTH: describe the files and folders that the text in T names
  local ind="$1" depth="$2" x p nf=0 nfound=0 nvar=0 kids="" k   # private variables
  IFS="$NL"; for x in $(refs_in); do IFS="$DEFIFS";
    [ -z "$x" ] && continue
    p="$(expand_path "$x" "$PROOT")"              # full path, if it can be worked out
    if [ -z "$p" ]; then nvar=$((nvar+1)); continue; fi
    case "$p" in
      PROJ:*) p="$(resolve_rel "${p#PROJ:}")";;
      REL:*) p="$(resolve_rel "${p#REL:}")"; [ -z "$p" ] && continue;;   # a relative name that exists nowhere is just text
    esac
    case "$p" in /bin/*|/sbin/*|/usr/*|/System/*|/opt/*|/dev/*|/etc/*|/private/etc/*|/Applications/*|/Library/Developer/*) continue;; esac   # programs and system files are not "files it names"
    case "$p" in /*) p="$(norm_path "$p")";; esac
    nf=$((nf+1))
    [ -z "$p" ] && continue
    { [ -e "$p" ] || [ -L "$p" ]; } || continue   # not on disk now
    nfound=$((nfound+1))
    kids="$kids$p
"
  done; IFS="$DEFIFS"
  say "${ind}files or folders it names: $nf (on disk now: $nfound; built from other variables, can't tell: $nvar)"
  IFS="$NL"; for k in $kids; do IFS="$DEFIFS";                        # describe each one that exists
    [ -z "$k" ] && continue
    seen "$k" && { say "${ind}  $(show_name "$k"): described above"; continue; }
    if ! path_gate "$k"; then say "${ind}  $(show_name "$k"): $GATE_MSG"; continue; fi
    if [ -d "$k" ]; then
      if in_vault "$k"; then say "${ind}  $(show_name "$k"): a MainVault folder (see sections 0-2)"; else say "${ind}  folder: $(show_name "$k")"; dir_times "$k" "${ind}    "; fi
    elif is_script "$k"; then
      say "${ind}  script: $(show_name "$k")"
      if [ "$depth" -lt 2 ]; then report_script "$k" "${ind}    " 2; else say "${ind}    (not looked into further)"; fi
    elif in_vault "$k"; then                      # a MainVault file (a note or other data): never opened, its time only
      say "${ind}  file: $(show_name "$k")"; say "${ind}    last written: $(mtime_of "$k"); last written between 10:10 and 10:25 AM on Mar 18: $(yn test "$(in_window "$k" m "$WIN_START" "$WIN_END" -maxdepth 0)" -gt 0) (MainVault files are never opened)"
    else
      say "${ind}  file: $(show_name "$k")"; file_times "$k" "${ind}    "
    fi
  done; IFS="$DEFIFS"
}                                                 # end of report_refs

report_script() {                                 # FILE IND DEPTH: what one script does, in yes/no answers
  local f="$1" ind="$2" depth="$3" lg            # private variables
  if ! path_gate "$f"; then say "${ind}$GATE_MSG"; return; fi
  lg="$(lang_of "$f")"
  T="$(head -c 2000000 "$f" 2>/dev/null | tr -d '\000' | clean_redir)"   # its text, in memory only (never printed)
  say "${ind}kind: $lg script; last changed: $(mtime_of "$f")"
  flags_say "$ind" "$lg"
  report_refs "$ind" "$depth"
  T=""                                            # forget the text
}                                                 # end of report_script

report_inline() {                                 # TEXT IND: what an inline command (not a script file) does
  T="$(printf '%s' "$1" | clean_redir)"           # in memory only
  flags_say "$2" shell
  report_refs "$2" 1
  T=""
}                                                 # end of report_inline

# json_flat FILE: hand back (to the script, never the screen) every value in a JSON file as "path<TAB>value".
json_flat() {
  awk '
    function skip() { while (p <= n && index(" \t\r\n", substr(s, p, 1))) p++ }
    function str(   o, c, c2) { o = ""; p++
      while (p <= n) { c = substr(s, p, 1)
        if (c == "\\") { c2 = substr(s, p + 1, 1); if (c2 == "n" || c2 == "t" || c2 == "r") o = o " "; else if (c2 == "u") { o = o "?"; p += 4 } else o = o c2; p += 2; continue }
        if (c == "\"") { p++; return o }
        o = o c; p++ }
      return o }
    function val(path,   c, k, i, lit) { if (++steps > 4 * n + 1000) exit; skip(); c = substr(s, p, 1)
      if (c == "{") { p++; skip(); if (substr(s, p, 1) == "}") { p++; return }
        while (p <= n) { skip(); if (substr(s, p, 1) != "\"") return; k = str(); skip(); p++
          val(path == "" ? k : path "." k); skip(); c = substr(s, p, 1); p++; if (c != ",") return }
        return }
      if (c == "[") { p++; skip(); if (substr(s, p, 1) == "]") { p++; return }; i = 0
        while (p <= n) { val(path "[" i "]"); i++; skip(); c = substr(s, p, 1); p++; if (c != ",") return }
        return }
      if (c == "\"") { print path "\t" str(); return }
      lit = ""; while (p <= n && !index(",}] \t\r\n", substr(s, p, 1))) { lit = lit substr(s, p, 1); p++ }
      print path "\t" lit }
    { s = s $0 "\n" }
    END { n = length(s); p = 1; steps = 0; val("") }' "$1" 2>/dev/null
}                                                 # end of json_flat

# hook_cmds FILE SOURCE: hand back "event<TAB>source<TAB>command" for every command hook in a settings or hooks file.
hook_cmds() {
  json_flat "$1" | HSRC="$2" awk -F'\t' '
    BEGIN { src = ENVIRON["HSRC"] }
    $1 ~ /^hooks\.[A-Za-z]+\[[0-9]+\]\.hooks\[[0-9]+\]\.(command|args\[[0-9]+\])$/ {
      ev = $1; sub(/^hooks\./, "", ev); sub(/\[.*/, "", ev)
      key = $1; sub(/\.(command|args\[[0-9]+\])$/, "", key)
      v = $0; sub(/^[^\t]*\t/, "", v)
      if (key in c) c[key] = c[key] " " v; else { c[key] = v; e[key] = ev; ord[++m] = key } }
    END { for (i = 1; i <= m; i++) print e[ord[i]] "\t" src "\t" c[ord[i]] }'
}                                                 # end of hook_cmds

cmd_tokens() {                                    # split a command line into words, keeping quoted parts together (memory only)
  printf '%s\n' "$1" | awk '{ s = $0; n = length(s); tok = ""; q = ""
    for (i = 1; i <= n; i++) { c = substr(s, i, 1)
      if (q != "") { if (c == q) q = ""; else tok = tok c; continue }
      if (c == "\"" || c == "'"'"'") { q = c; continue }
      if (index(" \t;|&()<>", c)) { if (tok != "") print tok; tok = ""; continue }
      tok = tok c }
    if (tok != "") print tok }'
}                                                 # end of cmd_tokens

good_event() { case " $EVENTS " in *" $1 "*) echo "$1";; *) echo "(an event name not on the known list)";; esac; }   # print only known event names

safe_file_for_settings() {                        # true if a settings or hooks file may be read (same rules as section 4)
  local f="$1"
  case "$f" in "$VAULT"/*) ancestors_ok "${f#"$VAULT"/}" || return 1;; esac
  [ ! -L "$f" ] && [ -f "$f" ] && [ -r "$f" ] && ! is_dataless "$f" && ! in_cloudsync "${f/#$VAULT/}"
}                                                 # end of safe_file_for_settings

plist_args() {                                    # TXT: the job's program and arguments, one per line (memory only)
  local txt="$1"
  if printf '%s' "$txt" | grep -q '=>'; then      # plutil -p form
    printf '%s\n' "$txt" | awk '
      /^[[:space:]]*"Program" => "/ { v = $0; sub(/^[^"]*"Program" => "/, "", v); sub(/"[[:space:]]*$/, "", v); prog = v }
      /^[[:space:]]*"ProgramArguments" => \[/ { inarr = 1; next }
      inarr && /^[[:space:]]*\]/ { inarr = 0; next }
      inarr && /^[[:space:]]*[0-9]+ => "/ { v = $0; sub(/^[[:space:]]*[0-9]+ => "/, "", v); sub(/"[[:space:]]*$/, "", v); args[++na] = v }
      END { if (prog != "") print prog; else if (na > 0) print args[1]; for (i = 2; i <= na; i++) print args[i]
            if (prog != "" && na > 0) for (i = 1; i <= na; i++) if (i == 1) continue }'
  else                                            # XML form
    one="$(printf '%s' "$txt" | tr '\n\t' '  ')"
    pr="$(printf '%s' "$one" | sed -n 's|.*<key>Program</key>[[:space:]]*<string>\([^<]*\)</string>.*|\1|p' | head -1)"
    ar="$(printf '%s' "$one" | sed -n 's|.*<key>ProgramArguments</key>[[:space:]]*<array>\(.*\)|\1|p' | sed 's|</array>.*||' | grep -o '<string>[^<]*</string>' | sed 's|<string>||; s|</string>||')"
    if [ -n "$pr" ]; then printf '%s\n' "$pr"; printf '%s\n' "$ar" | sed '1d'; else printf '%s\n' "$ar"; fi
  fi
}                                                 # end of plist_args


job_state() {                                     # RAW-LABEL: loaded and running now? (from launchctl list, kept in memory)
  local pid                                       # a private variable
  [ "$OS" = "Darwin" ] || { echo "loaded now: unknown; running now: unknown"; return; }
  pid="$(printf '%s\n' "$LLF" | JL="$1" awk -F'\t' 'NR > 1 && $3 == ENVIRON["JL"] { print $1; exit }')"   # the label goes in through the environment (awk -v would mangle odd labels)
  if [ -z "$pid" ]; then echo "loaded now: no; running now: no"
  elif [ "$pid" = "-" ]; then echo "loaded now: yes; running now: no"
  else echo "loaded now: yes; running now: yes"; fi
}                                                 # end of job_state

app_name() {                                      # NAME-OR-PATH: an app's name if it is on the fixed list, otherwise a fixed phrase
  local a="${1%/}"; a="${a##*/}"; a="${a%.app}"   # the name without folders or .app
  case "|$APPS_OK|" in *"|$a|"*) printf 'the app %s' "$a";; *) printf 'an app (name not shown)';; esac
}                                                 # end of app_name

describe_runner() {                               # ARGS RUNNER IND: what a launchd job or process with a script runner does
  local pa="$1" rn="$2" ind="$3" a prev="" sc="" inl="" i=0 x   # private variables
  case "$rn" in
    open)                                         # /usr/bin/open: say what it opens, in fixed words
      IFS="$NL"; for a in $pa; do IFS="$DEFIFS";
        i=$((i+1)); [ "$i" -eq 1 ] && continue    # skip "open" itself
        if [ "$prev" = "-a" ] || [ "$prev" = "-b" ]; then say "${ind}opens: $(app_name "$a")"; prev=""; continue; fi
        case "$a" in
          -a|-b) prev="$a";;
          -*) ;;
          *://*) say "${ind}opens: a web or app link (not shown)";;
          *.app|*.app/) say "${ind}opens: $(app_name "$a")";;
          *) x="$(expand_path "$a")"; case "$x" in /*) say "${ind}opens: $(show_name "$x")";; *) say "${ind}opens: something (not shown)";; esac;;
        esac
      done; IFS="$DEFIFS"
      ;;
    *)                                            # a shell or other script runner
      IFS="$NL"; for a in $pa; do IFS="$DEFIFS";
        i=$((i+1)); [ "$i" -eq 1 ] && continue
        if [ "$prev" = "-c" ] || [ "$prev" = "-e" ]; then inl="$a"; break; fi
        case "$a" in -c|-e) prev="$a";; -*) ;; *) sc="$a"; break;; esac
      done; IFS="$DEFIFS"
      if [ -n "$inl" ]; then say "${ind}runs an inline command (not shown):"; report_inline "$inl" "${ind}  "
      elif [ -n "$sc" ]; then
        x="$(expand_path "$sc")"; case "$x" in REL:*|PROJ:*|'') x="";; esac
        if [ -z "$x" ]; then say "${ind}runs a script given by a relative name or variable (not shown)"
        else
          say "${ind}script it runs: $(show_name "$x")"
          if seen "$x"; then say "${ind}  described above"; else report_script "$x" "${ind}  " 1; fi
        fi
      else say "${ind}runs no script file (only options)"; fi
      ;;
  esac
}                                                 # end of describe_runner

runner_of() {                                     # PROGRAM-PATH: the runner's name from a fixed list, or nothing
  case "${1##*/}" in bash|sh|zsh|dash|ksh|open|osascript|python|python3|node|perl|ruby) printf '%s' "${1##*/}";; esac
}                                                 # end of runner_of

# ---------- the checks ----------

main() {
set -f                                            # never expand * or ? in names (lists below are split on newlines only)
exec 2> >(err_digest)                             # error messages are turned into line numbers and fixed words (names are dropped)
exec 3>&1                                         # a second handle on the output, so progress lines can be shown from inside $( )
PROG_T=$SECONDS
# ----- 0. Header, the 7 folders' times (read FIRST), access check and completeness -----
say "=== What changed MainVault at 10:17? (read-only, v7) ==="            # title
say "Run at: $(date '+%Y-%m-%d %H:%M:%S %Z')"     # when you ran it, with your time zone
TZN="$(clean "$(date +%Z)")"                      # the time zone's short name
say "Time zone on this Mac: $TZN  (the window below is in this time zone)"   # so we know which time zone the window is in
if [ "$OS" = "Darwin" ]; then                     # on a Mac only:
  v="$(sw_vers -productVersion 2>/dev/null)"      # the full version, kept in memory
  say "macOS major version: $(clean "${v%%.*}")"  # print only the major number (for example 15)
fi                                                # end of the Mac-only part
say "Window checked: $WIN_START to $WIN_END (tight: $TIGHT_START to $TIGHT_END)"   # the times we look between
TS_E="$(to_epoch "$TIGHT_START")"; TE_E="$(to_epoch "2026-03-18 10:19:59")"   # the tight window in seconds
WS_E="$(to_epoch "$WIN_START")"; WE_E="$(to_epoch "$WIN_END")"                 # the wider window in seconds
DS_E="$(to_epoch "2026-03-18 00:00:00")"; DE_E="$(to_epoch "2026-03-19 00:00:00")"   # the whole day in seconds
badt=no; for v in "$TS_E" "$TE_E" "$WS_E" "$WE_E" "$DS_E" "$DE_E"; do case "$v" in ''|*[!0-9]*) badt=yes;; esac; done   # all six must be plain numbers
if [ "$badt" = yes ]; then TS_E=1; TE_E=0; WS_E=1; WE_E=0; DS_E=1; DE_E=0; say "  (could not work out the window in seconds; date-in-seconds matches are switched off)"; fi
say ""                                            # blank line

# ----- 10. The Mac's own log: does it still reach 10:17, and what ran then (counts only) -----
say "=== 10. Mac log at 10:16-10:19 AM (checked first, because the log deletes old entries; counts only) ==="   # section title
if [ "$OS" = "Darwin" ] && command -v log >/dev/null 2>&1; then   # Mac with the log tool
  adm=no; id -Gn 2>/dev/null | tr ' ' '\n' | grep -qx admin && adm=yes   # is this account in the admin group?
  say "  your account is an administrator (reading the log is reported to need this): $adm"
  PD="/private/var/db/diagnostics/Persist"        # where macOS keeps the main log store (Eclectic Light, see the test log)
  old=""                                          # creation time of the oldest file in the main store, in seconds
  if [ -d "$PD" ] && ls "$PD" >/dev/null 2>&1; then   # only if this account can list it
    IFS="$NL"; for lf in $( { find "$PD" -mindepth 1 -maxdepth 1 -name '*.tracev3' -type f -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$lf" in *"$SOH"*) lf="$(printf '%s' "$lf" | tr '\001' '\n')";; esac; # each log file (names are numbers; never printed)
      b="$(stat -f %B "$lf" 2>/dev/null)"         # its creation time in seconds (BSD stat %B)
      case "$b" in ''|*[!0-9]*) continue;; esac   # skip anything that isn't a plain number
      if [ -z "$old" ] || [ "$b" -lt "$old" ]; then old="$b"; fi   # keep the oldest
    done; IFS="$DEFIFS"
  fi
  COVER=""                                        # yes / no / "" (could not tell from the store)
  if [ -n "$old" ] && [ "$old" -gt 0 ]; then      # the store's start is known
    say "  the main log store (Persist) now starts at: $(epoch_to_local "$old")"
    if [ "$badt" = yes ]; then COVER=""; elif [ "$old" -le "$TS_E" ]; then COVER=yes; else COVER=no; fi
  else
    say "  the main log store's folder could not be read, so coverage is judged from the entries below"
  fi
  say "  reading the log for 10:16-10:19 AM (this can take a few minutes; the Mac can be used meanwhile)..."
  log show --start "$TIGHT_START" --end "$TIGHT_END" --style ndjson 2>/dev/null | awk -v list="$LOGPROCS" -v cover="$COVER" '
    BEGIN { n = split(list, L, "|") }             # the fixed list of program names
    function field(name,   i, r, j, k) {           # the text value of one "name" : "value" field on this line
      i = index($0, "\"" name "\""); if (!i) return ""
      r = substr($0, i + length(name) + 2); j = index(r, "\""); if (!j) return ""
      r = substr(r, j + 1); k = index(r, "\""); if (!k) return ""
      return substr(r, 1, k - 1) }
    NR % 20000 == 0 { printf "  (still reading the log: %d lines so far)\n", NR; fflush() }   # a sign of life on a busy log
    { p = field("processImagePath"); if (p == "") next   # not a log entry
      gsub(/\\\//, "/", p)                         # undo JSON escaping of slashes
      tot++
      t = field("messageType")                    # Default, Info, Debug, Error or Fault
      if (t == "Default" || t == "Info" || t == "Debug" || t == "Error" || t == "Fault") ty[t]++; else ty["other"]++
      if (index($0, "MainVault")) mc++                # entries that mention MainVault (counted, never kept)
      if (index($0, "CloudSync~md~notesapp") || index($0, "Mobile Documents")) mi++
      if (index($0, ".claude")) ml++
      if (index(p, "/claude/versions/")) { cc++; next }   # the Claude Code program is named by its version
      b = p; sub(/.*\//, "", b); best = ""
      for (i = 1; i <= n; i++) if ((b == L[i] || index(b, L[i] " ") == 1) && length(L[i]) > length(best)) best = L[i]
      if (best != "") cnt[best]++ }
    END {
      printf "  log entries in that window: %d (kinds: Default %d, Info %d, Debug %d, Error %d, Fault %d)\n", tot, ty["Default"], ty["Info"], ty["Debug"], ty["Error"], ty["Fault"]
      for (i = 1; i <= n; i++) if (cnt[L[i]] > 0) printf "    %s: %d\n", L[i], cnt[L[i]]
      if (cc > 0) printf "    Claude Code (claude/versions): %d\n", cc
      printf "  (other programs are only included in the total)\n"
      printf "  entries mentioning MainVault: %d; mentioning the Notesapp CloudSync folder: %d; mentioning .claude: %d (macOS often hides paths as <private>, so 0 here proves nothing)\n", mc, mi, ml
      if (cover == "yes") print "  -> COVERED: the main log store still reaches back past 10:16 AM on Mar 18."
      else if (cover == "no") { if (tot > 0) print "  -> NOT COVERED by the main store: it starts after 10:16 AM. The entries above came from longer-kept stores."; else print "  -> NOT COVERED: the log no longer reaches 10:16 AM on Mar 18." }
      else if (tot == 0) print "  -> NOT COVERED, or this account cannot read the log: no entries came back."
      else if (ty["other"] == tot) print "  -> COVERED, at least partly: entries came back (their kinds could not be read, so this is less certain)."
      else if (ty["Default"] + ty["Info"] == 0) print "  -> MOSTLY NOT COVERED: only error and fault entries remain for that time."
      else print "  -> COVERED, at least partly: ordinary entries still exist for that time." }'
else                                              # not a Mac, or no log tool
  say "  not available on this computer, SKIPPED"
fi                                                # end of the log section
say ""                                            # blank line

if is_dataless "$VAULT"; then                     # the vault folder itself is CloudSync-only
  say "STOPPED: the MainVault folder itself is CloudSync-only. Looking inside it might make CloudSync download"
  say "its list of names, so nothing was checked. This answer is INCOMPLETE."
  say "=== Done. Stopped early on purpose (see above). Nothing was changed and nothing was saved. ==="
  return                                          # stop here
fi                                                # end of that check

# The main evidence: read the 7 folders' times and CloudSync flags before anything lists a folder.
# These are single look-ups (stat), and only through folders whose flags show they are downloaded.
say "=== 0. The seven folders' times, read first (before anything is listed) ==="   # section title
found=0                                           # how many of the seven folders exist
IFS="$NL"; for entry in $SUSPECTS; do IFS="$DEFIFS";                      # each folder in the list
  [ -z "$entry" ] && continue                     # skip empty lines
  c1="${entry%%:*}"; c2="${entry#*:}"; hit=""     # first and second place to look; where it was found
  for c in "$c1" "$c2"; do                        # try each place
    if ancestors_ok "$c" && [ ! -L "$VAULT/$c" ] && [ -d "$VAULT/$c" ]; then hit="$c"; break; fi   # found, by look-up only
  done                                            # end of the tries
  if [ -z "$hit" ]; then                          # not found, or a folder above it is CloudSync-only
    if ancestors_ok "$c1"; then say "- $c1: not found"; else say "- $c1: a folder above it is CloudSync-only, not looked up (INCOMPLETE)"; SKIPS=$((SKIPS+1)); fi
    continue                                      # next folder
  fi                                              # end of that part
  found=$((found+1))                              # count it
  say "- $hit: last modified $(mtime_of "$VAULT/$hit"); CloudSync-only: $(yn is_dataless "$VAULT/$hit")"   # its time and flag
done; IFS="$DEFIFS"
say ""                                            # blank line

say "=== setup: counting and listing the vault's folders ==="   # a step title, so an early stop can say where it was
top="$(ls -A "$VAULT" 2>/dev/null | wc -l | tr -d ' ')"   # how many items Terminal can see at the vault's top level (the vault is downloaded, checked above; names never printed)
if [ "$top" -eq 0 ] || [ "$found" -eq 0 ]; then   # nothing visible: Terminal is probably blocked, or this is the wrong folder
  say "STOPPED: Terminal can see $top items in this folder and $found of the 7 folders."
  say "Either this isn't the MainVault folder, Terminal doesn't have access to CloudSync Drive or this folder,"
  say "or the folders above them are CloudSync-only. Any counts would read as 'nothing happened' when they"
  say "really mean 'couldn't look', so nothing else was checked."
  say "=== Done. Stopped early on purpose (see above). Nothing was changed and nothing was saved. ==="
  return                                          # stop here
fi                                                # end of the access check

say "  (this step and section 2 can take a few minutes on a big vault; a '(still working ...)' line appears about every 5 seconds)"
walk "$VAULT" "$VAULT/.git"                       # find every folder in the vault that is safe to list (.git left out)
VDIRS=("${WALK[@]}"); DLDIRS="$WALK_DL"           # keep the list, and how many CloudSync-only folders were NOT listed
SKIPS=$((SKIPS + DLDIRS))                         # each one is a gap in the answer
say "Vault folders listed: ${#VDIRS[@]}; CloudSync-only folders NOT listed: $DLDIRS"   # print both counts
if [ "$DLDIRS" -gt 0 ]; then                      # some were not listed
  say "  WARNING: anything inside those $DLDIRS folders is not counted below, so this answer will be INCOMPLETE."
fi                                                # end of the warning

GITBIN=""                                         # the full path of a git that is safe to call, if any
if [ "$DLDIRS" -eq 0 ] && [ -d "$VAULT/.git" ] && [ ! -L "$VAULT/.git" ] && ! is_dataless "$VAULT/.git"; then   # no CloudSync-only folders, and .git is downloaded
  if can_read "$VAULT/.git/index" && can_read "$VAULT/.git/HEAD" && can_read "$VAULT/.git/config"; then   # the files git opens are downloaded
    if [ "$OS" = "Darwin" ]; then                 # on a Mac:
      # /usr/bin/git is a stand-in that pops up an installer if Apple's developer tools are missing, so check first.
      if xcode-select -p >/dev/null 2>&1; then GITBIN=/usr/bin/git        # Apple's developer tools are installed
      elif [ -x /opt/homebrew/bin/git ]; then GITBIN=/opt/homebrew/bin/git # Homebrew on Apple silicon
      elif [ -x /usr/local/bin/git ]; then GITBIN=/usr/local/bin/git      # Homebrew on Intel
      fi                                          # end of the choice
    else                                          # anywhere else (testing):
      GITBIN="$(command -v git 2>/dev/null)"      # git's full path, if it exists
    fi                                            # end of the choice
  fi                                              # end of the files check
fi                                                # end of the git decision

key=0; kdl=0                                      # files this check needs to read, and how many of them are CloudSync-only
for kf in .claude/settings.json .claude/settings.local.json Nbox/.claude/settings.json Nbox/.claude/settings.local.json .notesapp/community-plugins.json .notesapp/plugins/notesapp-git/data.json .git/index .git/HEAD .git/config .git/logs/HEAD; do   # fixed list
  ancestors_ok "$kf" || continue                  # a folder above it is CloudSync-only (already counted above)
  [ -e "$VAULT/$kf" ] || continue                 # only ones that exist
  key=$((key+1)); is_dataless "$VAULT/$kf" && kdl=$((kdl+1))   # count it, and count it again if CloudSync-only
done                                              # end of the fixed list
IFS="$NL"; for f in $( { vfiles "$VAULT/Nbox/Scripts"; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; # script files under Nbox/Scripts, by ending only
  has_script_ending "$f" && { key=$((key+1)); is_dataless "$f" && kdl=$((kdl+1)); }
done; IFS="$DEFIFS"
say "Vault files this check needs: $key; CloudSync-only (will be skipped): $kdl"   # print both counts
if [ "$kdl" -gt 0 ]; then                         # some will be skipped
  say "  WARNING: $kdl of them are CloudSync-only, so this answer will be INCOMPLETE. Downloading them is a separate step for you to decide."
fi                                                # end of the warning
BIRTH=no; birth_ok "$VAULT" && BIRTH=yes          # can this disk tell us when files were created?
say "Creation times available: $BIRTH"            # print that answer
say ""                                            # blank line

# ----- 1. The seven folders -----
say "=== 1. The seven folders stamped 10:17 ==="   # section title
IFS="$NL"; for entry in $SUSPECTS; do IFS="$DEFIFS";                      # one folder per line from the SUSPECTS list
  [ -z "$entry" ] && continue                     # skip empty lines
  rel=""                                          # where we found it (none yet)
  c1="${entry%%:*}"; c2="${entry#*:}"             # first and (if given) second place to look
  for c in "$c1" "$c2"; do                        # try each place
    if ancestors_ok "$c" && [ ! -L "$VAULT/$c" ] && [ -d "$VAULT/$c" ]; then rel="$c"; break; fi   # stop at the first one that exists (look-up only)
  done                                            # end of the tries
  if [ -z "$rel" ]; then say "- $c1: not found or not looked up (see section 0)"; continue; fi   # the name shown is our own fixed text
  d="$VAULT/$rel"                                 # the full path, used but never printed
  say "- $rel  (its time is in section 0)"        # the folder's name from our fixed list
  if is_dataless "$d"; then                       # the folder itself is CloudSync-only
    say "    folder is CloudSync-only: not listed (INCOMPLETE)"   # never list it
    say "    -> folder changed in the window but nothing inside shows a change: can't tell (folder is CloudSync-only)"
    SKIPS=$((SKIPS+1))                            # count it as skipped
    continue                                      # next folder
  fi                                              # end of that check
  total="$(find "$d" -mindepth 1 -maxdepth 1 -print0 2>/dev/null | count0)"            # items directly inside
  hidden="$(find "$d" -mindepth 1 -maxdepth 1 -name '.*' -print0 2>/dev/null | count0)" # of those, hidden ones (names start with .)
  say "    items directly inside: $total (hidden: $hidden)"           # print both counts
  cm="$(in_window "$d" m "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1)"              # items modified in the window
  cc="$(in_window "$d" c "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1)"              # items whose status changed (renamed, CloudSync, permissions) in the window
  hm="$(in_window "$d" m "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1 -name '.*')"   # hidden items modified in the window
  say "    items inside modified in window: $cm (hidden ones: $hm); status-changed in window: $cc"   # print those counts
  cb="n/a"                                        # creation count, if the disk supports it
  if [ "$BIRTH" = yes ]; then cb="$(in_window "$d" B "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1)"; fi   # items created in the window
  say "    items inside created in window: $cb"   # print it
  say "    .DS_Store (Finder's own file) modified in window: $(yn test "$(in_window "$d" m "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1 -name .DS_Store)" -gt 0)"   # Finder activity?
  ph="$(find "$d" -mindepth 1 -maxdepth 1 -name '.*.cloudsync' -print0 2>/dev/null | count0)"   # old-style CloudSync stand-in files
  say "    old-style CloudSync placeholders (.cloudsync) inside: $ph"       # print the count
  if [ "$OS" = "Darwin" ]; then                   # on a Mac only:
    dl=0                                          # count of CloudSync-only items inside
    IFS="$NL"; for x in $( { find "$d" -mindepth 1 -maxdepth 1 -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$x" in *"$SOH"*) x="$(printf '%s' "$x" | tr '\001' '\n')";; esac; is_dataless "$x" && dl=$((dl+1)); done; IFS="$DEFIFS"   # check each item's flag
    say "    items inside that are CloudSync-only now: $dl"              # print the count
  fi                                              # end of the Mac-only part
  ci="$(dataless_in_window "$d")"                 # status changed in the window AND CloudSync-only now
  say "    items inside that changed status in window and are CloudSync-only now: $ci"   # print it
  fw="$(in_window "$d" m "$WIN_START" "$WIN_END" -maxdepth 0)"        # 1 if the folder itself still shows a time in the window
  if [ "$fw" -gt 0 ] && [ "$cm" -eq 0 ] && [ "$cc" -eq 0 ] && { [ "$cb" = "n/a" ] || [ "$cb" -eq 0 ]; }; then   # folder changed, nothing inside did
    say "    -> folder changed in the window but nothing inside shows a change: yes (points to something deleted or renamed away, or a temporary file made and removed)"
  else                                            # otherwise
    say "    -> folder changed in the window but nothing inside shows a change: no"
  fi                                              # end of that verdict
  if [ "$cm" -eq 0 ] && [ "$cc" -gt 0 ]; then     # status changed but nothing was modified
    if [ "$ci" != "n/a" ] && [ "$ci" -gt 0 ]; then   # and some of those are CloudSync-only now
      say "    -> items changed status without being modified, and $ci are CloudSync-only now: points to CloudSync evicting (offloading) them"
    else                                          # not CloudSync-only now
      say "    -> items changed status without being modified: points to CloudSync downloading or evicting, a rename, or a permission change"
    fi                                            # end of the CloudSync choice
  fi                                              # end of that hint
  if [ -n "$GITBIN" ]; then                       # if read-only git checks can run:
    gd="$("$GITBIN" -C "$VAULT" -c core.fsmonitor=false -c core.hooksPath=/dev/null --no-optional-locks ls-files -z --deleted -- "$rel/" 2>/dev/null | count0)"   # tracked files now missing (only counted)
    say "    git: tracked files now missing from disk: $gd"   # print the count
  fi                                              # end of the git part
done; IFS="$DEFIFS"
say ""                                            # blank line

# ----- 2. Whole vault, in the window -----
say "=== 2. Whole vault in the window (counts only, .git left out) ==="   # section title
say "  (only folders that are downloaded were looked in; $DLDIRS CloudSync-only folders were not)"
say "  files modified: $(wcount m "$WIN_START" "$WIN_END" -type f)"            # files changed in the window
say "  folders modified: $(wcount m "$WIN_START" "$WIN_END" -type d)"          # folders changed in the window
say "  items status-changed: $(wcount c "$WIN_START" "$WIN_END")"              # renamed, moved in, CloudSync, or permissions changed
if [ "$BIRTH" = yes ]; then                       # if the disk records creation times:
  say "  items created: $(wcount B "$WIN_START" "$WIN_END")"                   # new items in the window
fi                                                # end of that part
say "  folders modified in the tight window (10:16-10:19): $(wcount m "$TIGHT_START" "$TIGHT_END" -type d)"   # how many folders share the 10:17 stamp
cf=0                                              # CloudSync conflict copies (names ending " 2")
j=0; PROG_T=$SECONDS; for dd in "${VDIRS[@]}"; do j=$((j+1)); tick "folder" "$j" "${#VDIRS[@]}"; cf=$((cf + $(find "$dd" -mindepth 1 -maxdepth 1 \( -name '* 2' -o -name '* 2.*' \) -print0 2>/dev/null | count0))); done   # one level per safe folder
say "  CloudSync conflict copies (names ending ' 2'): $cf"   # sync duplicates, counted
if [ -d "$VAULT/.trash" ] && [ ! -L "$VAULT/.trash" ] && ! is_dataless "$VAULT/.trash"; then   # Notesapp's own trash folder, downloaded
  say "  Notesapp .trash folder: present; items put there in window: $(in_window "$VAULT/.trash" c "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1)"   # things Notesapp deleted then
elif [ -d "$VAULT/.trash" ]; then                 # present but CloudSync-only
  SKIPS=$((SKIPS+1)); say "  Notesapp .trash folder: CloudSync-only, not listed (INCOMPLETE)"
else                                              # no Notesapp trash folder
  say "  Notesapp .trash folder: not present"
fi                                                # end of that part
if [ ! -e "$HOME/.Trash" ]; then                  # no Mac Trash folder at all
  say "  Mac Trash: folder not present"
elif ls "$HOME/.Trash" >/dev/null 2>&1; then      # Terminal can see inside it
  say "  Mac Trash: items put there in window: $(in_window "$HOME/.Trash" c "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1)"   # things moved to Trash then
else                                              # present but blocked
  say "  Mac Trash: present but not readable from Terminal (macOS privacy setting), skipped"
fi                                                # end of that part
say ""                                            # blank line

# ----- 3. git -----
say "=== 3. git (read-only) ==="                  # section title
G="$VAULT/.git"                                   # git's own folder
if [ ! -d "$G" ]; then                            # no git here
  say "  .git folder: not present"
elif [ -L "$G" ] || is_dataless "$G"; then        # a symlink, or CloudSync-only: do not look inside
  SKIPS=$((SKIPS+1)); say "  .git folder: CloudSync-only or a symlink, not looked in (INCOMPLETE)"
else                                              # git is here and downloaded
  say "  .git/index modified in window: $(yn test "$(in_window "$G/index" m "$WIN_START" "$WIN_END" -maxdepth 0)" -gt 0)"   # did git touch its index then?
  say "  .git/index.lock exists now (a git command was cut off): $(yn test -e "$G/index.lock")"   # a leftover lock file
  walk "$G/objects"                               # git's object folders that are safe to list
  go=0; j=0; PROG_T=$SECONDS; for dd in "${WALK[@]}"; do j=$((j+1)); tick "git folder" "$j" "${#WALK[@]}"; go=$((go + $(in_window "$dd" c "$WIN_START" "$WIN_END" -mindepth 1 -maxdepth 1 -type f))); done   # one level per safe folder
  if [ "$WALK_DL" -gt 0 ]; then SKIPS=$((SKIPS+1)); say "  git objects created/changed in window: $go ($WALK_DL CloudSync-only object folders not listed, INCOMPLETE)"
  else say "  git objects created/changed in window: $go"; fi   # new commits or saved file versions
  if [ -d "$G/hooks" ] && [ ! -L "$G/hooks" ] && ! is_dataless "$G/hooks"; then   # only list it if downloaded
    say "  .git/hooks: active hooks (not .sample): $(find "$G/hooks" -mindepth 1 -maxdepth 1 -type f ! -name '*.sample' -print0 2>/dev/null | count0)"   # git hooks that would run
  else                                            # missing, a symlink or CloudSync-only
    say "  .git/hooks: not present, or CloudSync-only, not listed"
  fi                                              # end of that part
  if ancestors_ok ".git/logs/HEAD" && can_read "$G/logs/HEAD"; then   # git's own history of what HEAD did (the reflog)
    s="$(to_epoch "$WIN_START")"; e="$(to_epoch "$WIN_END")"                       # window in seconds
    ds="$(to_epoch "2026-03-18 00:00:00")"; de="$(to_epoch "2026-03-19 00:00:00")"  # the whole day in seconds
    # Each reflog line ends: <seconds> <zone> TAB <action>: <message>. We keep only the
    # seconds and the action word, and print the action only if it is on git's fixed list.
    awk -F'\t' -v s="$s" -v e="$e" -v ds="$ds" -v de="$de" '
      { n = split($1, a, " "); t = a[n-1] + 0     # the time, in seconds
        act = $2; sub(/:.*/, "", act)             # the action word, without the message
        if (act !~ /^(commit|commit \(initial\)|commit \(amend\)|commit \(merge\)|checkout|reset|merge|pull|rebase|cherry-pick|clone|revert|branch)$/) act = "other"   # anything else is just "other"
        if (t >= ds && t < de) day++              # count entries that day
        if (t >= s && t <= e) { win++; cnt[act]++ } }   # count entries in the window, by action
      END { printf "  reflog entries on 2026-03-18: %d; in window: %d\n", day, win   # the counts
            for (k in cnt) printf "    in window, action %s: %d\n", k, cnt[k] }' "$G/logs/HEAD" 2>/dev/null
  elif ! ancestors_ok ".git/logs/HEAD"; then      # the logs folder is CloudSync-only
    SKIPS=$((SKIPS+1)); say "  reflog: its folder is CloudSync-only, SKIPPED"
  elif [ -e "$G/logs/HEAD" ]; then                # it exists but is CloudSync-only or blocked
    is_dataless "$G/logs/HEAD" && SKIPS=$((SKIPS+1))   # count it as skipped if CloudSync-only
    say "  reflog: CloudSync-only or unreadable, SKIPPED"
  else                                            # no reflog at all
    say "  reflog: not present"
  fi                                              # end of the reflog part
  if [ -n "$GITBIN" ]; then                       # if read-only git checks can run:
    say "  tracked files now missing from disk (whole vault): $("$GITBIN" -C "$VAULT" -c core.fsmonitor=false -c core.hooksPath=/dev/null --no-optional-locks ls-files -z --deleted 2>/dev/null | count0)"   # counted, never listed
  else                                            # git not usable
    SKIPS=$((SKIPS+1))                            # count it as skipped
    say "  git program: not run (not installed, or git's index, HEAD or config is CloudSync-only, or some vault folder is CloudSync-only); SKIPPED"
  fi                                              # end of that part
fi                                                # end of the git section
say ""                                            # blank line

# ----- 4. Claude Code hooks -----
say "=== 4. Claude Code hooks (event names and counts only) ==="   # section title
hook_summary "User settings (~/.claude/settings.json)" "$HOME/.claude/settings.json"                       # your settings for every project
hook_summary "User local settings (~/.claude/settings.local.json)" "$HOME/.claude/settings.local.json"     # checked just in case
hook_summary "Vault settings (.claude/settings.json)" "$VAULT/.claude/settings.json"                        # the vault's project settings
hook_summary "Vault local settings (.claude/settings.local.json)" "$VAULT/.claude/settings.local.json"      # the vault's personal settings
hook_summary "Nbox folder settings (Nbox/.claude/settings.json)" "$VAULT/Nbox/.claude/settings.json"        # if Claude Code is opened in Nbox/
hook_summary "Nbox folder local settings (Nbox/.claude/settings.local.json)" "$VAULT/Nbox/.claude/settings.local.json"
MS="/Library/Application Support/ClaudeCode"      # the managed (organization) settings folder on a Mac (Claude Code docs)
hook_summary "Managed settings (managed-settings.json)" "$MS/managed-settings.json"   # the main policy file
n=0                                               # managed drop-in files
IFS="$NL"; for f in $( { find "$MS/managed-settings.d" -mindepth 1 -maxdepth 1 -name '*.json' -type f -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; # each .json file in managed-settings.d
  n=$((n+1)); hook_summary "Managed drop-in file #$n (managed-settings.d)" "$f"   # numbered, not named
done; IFS="$DEFIFS"
hook_summary "Cached organization settings (~/.claude/remote-settings.json)" "$HOME/.claude/remote-settings.json"   # server-managed settings copy (Claude Code docs)
n=0                                               # other .claude settings files deeper in the vault (their locations are not shown)
IFS="$NL"; for f in $( { for dd in "${VDIRS[@]}"; do case "$dd" in (*/.claude) find "$dd" -mindepth 1 -maxdepth 1 -name 'settings*.json' -type f -print0 2>/dev/null;; esac; done; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; # each settings file found
  case "$f" in "$VAULT/.claude/"*|"$VAULT/Nbox/.claude/"*) continue;; esac   # skip the ones already covered above
  n=$((n+1)); if private_path "$f"; then say "  Other vault settings file #$n: in a folder with a private-looking name, not opened"; continue; fi
  hook_summary "Other vault settings file #$n (location not shown)" "$f"   # numbered, not named
done; IFS="$DEFIFS"   # only downloaded .claude folders
say "  Other settings files elsewhere in the vault: $n"            # how many there were
n=0                                               # plugin hook files (plugin names are not shown)
IFS="$NL"; for f in $( { find "$HOME/.claude/plugins" -path '*/hooks/hooks.json' -type f -print0 2>/dev/null; vfiles "$VAULT/.claude" -path '*/hooks/hooks.json'; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; # each plugin hooks.json found
  n=$((n+1)); hook_summary "Plugin hook file #$n" "$f"             # numbered, not named
done; IFS="$DEFIFS"   # vault part: only downloaded folders
say "  Plugin hook files found: $n (old cached plugin versions can be counted too)"   # how many there were
n=0                                               # skills and subagents that define hooks in their frontmatter
IFS="$NL"; for f in $( { find "$HOME/.claude/skills" "$HOME/.claude/agents" "$HOME/.claude/plugins" -type f -name '*.md' -print0 2>/dev/null; vfiles "$VAULT/.claude" -name '*.md'; vfiles "$VAULT/Nbox/.claude" -name '*.md'; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; # each Markdown file in those folders
  if is_dataless "$f"; then SKIPS=$((SKIPS+1)); continue; fi   # CloudSync-only: skip and count it
  can_read "$f" || continue                       # blocked: skip
  fm="$(frontmatter "$f")"                        # its frontmatter, kept in memory only
  printf '%s' "$fm" | grep -Eq '^hooks:' || continue   # skip it unless it defines hooks
  n=$((n+1)); say "  Skill or agent file #$n with hooks: events: $(printf '%s' "$fm" | events_in)"   # numbered, with event names only
  printf '%s' "$fm" | script_refs                 # which Nbox/Scripts files it points to
done; IFS="$DEFIFS"   # vault part: only downloaded folders
say "  Skill or agent files that define hooks: $n"                 # how many there were
say ""                                            # blank line

# ----- 4b. What the hook scripts do -----
say "=== 4b. What the Claude Code hook scripts do (yes/no from a rough text match; nothing inside is shown) ==="   # section title
HK=""                                             # lines of "event<TAB>source<TAB>command", kept in memory only
add_hooks() {                                     # FILE SOURCE: add a settings or hooks file's command hooks to HK
  safe_file_for_settings "$1" || return           # same reading rules as section 4
  HK="$HK$(hook_cmds "$1" "$2")
"
}
add_hooks "$HOME/.claude/settings.json" "user settings"
add_hooks "$HOME/.claude/settings.local.json" "user local settings"
add_hooks "$VAULT/.claude/settings.json" "vault settings"
add_hooks "$VAULT/.claude/settings.local.json" "vault local settings"
add_hooks "$VAULT/Nbox/.claude/settings.json" "Nbox folder settings"
add_hooks "$VAULT/Nbox/.claude/settings.local.json" "Nbox folder local settings"
add_hooks "$MS/managed-settings.json" "managed settings"
IFS="$NL"; for f in $( { find "$HOME/.claude/plugins" -path '*/hooks/hooks.json' -type f -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; add_hooks "$f" "plugin:${f%/hooks/hooks.json}"; done; IFS="$DEFIFS"
SC=""; IN=""; nh=0                                # script uses ("path<TAB>event<TAB>source"), inline commands, hook count
IFS="$NL"; for hkl in $HK; do IFS="$DEFIFS"; ev="${hkl%%	*}"; hr="${hkl#*	}"; src="${hr%%	*}"; cmd="${hr#*	}"; # each command hook
  [ -z "$ev" ] && continue
  nh=$((nh+1))
  PROOT=""; case "$src" in plugin:*) PROOT="${src#plugin:}"; src="a plugin's hooks file";; esac   # a plugin's own folder, for ${CLAUDE_PLUGIN_ROOT}
  got=0
  IFS="$NL"; for tk in $(cmd_tokens "$cmd"; cmd_tokens "$cmd" | while IFS= read -r w; do case "$w" in (*' '*) cmd_tokens "$w";; esac; done); do IFS="$DEFIFS";                       # each word of the command
    [ -z "$tk" ] && continue
    p="$(expand_path "$tk" "$PROOT")"
    case "$p" in
      PROJ:*) r="${p#PROJ:}"; p="$(resolve_rel "$r")"; [ -z "$p" ] && p="PROJ-MISSING";;
      REL:*) has_script_ending "$p" || continue; p="$(resolve_rel "${p#REL:}")"; [ -z "$p" ] && p="PROJ-MISSING";;
      /*) has_script_ending "$p" || case "$p" in "$HOME/.claude/hooks/"*) ;; *) continue;; esac;;
      *) continue;;
    esac
    SC="$SC$p	$(good_event "$ev")	$src
"; got=1
  done; IFS="$DEFIFS"
  [ "$got" = 0 ] && IN="$IN$(good_event "$ev")	$src	$cmd
"
done; IFS="$DEFIFS"
AGG="$(printf '%s' "$SC" | awk -F'\t' 'NF >= 3 { if (!($1 in ev)) { ord[++n] = $1; ev[$1] = ""; so[$1] = "" }
   if (index(", " ev[$1] ", ", ", " $2 ", ") == 0) ev[$1] = (ev[$1] == "" ? $2 : ev[$1] ", " $2)
   if (index(", " so[$1] ", ", ", " $3 ", ") == 0) so[$1] = (so[$1] == "" ? $3 : so[$1] ", " $3) }
   END { for (i = 1; i <= n; i++) print ord[i] "\t" ev[ord[i]] "\t" so[ord[i]] }')"
ns="$(printf '%s' "$AGG" | grep -c .)"; ni="$(printf '%s' "$IN" | grep -c .)"
say "  command hooks found: $nh; script files they run: $ns; inline commands (no script file): $ni"
k=0; HOOKFILES=""                                 # the hook scripts, for section 4c (memory only)
IFS="$NL"; for hkl in $AGG; do IFS="$DEFIFS"; p="${hkl%%	*}"; hr="${hkl#*	}"; evs="${hr%%	*}"; srcs="${hr#*	}"; # each hook script
  [ -z "$p" ] && continue
  k=$((k+1))
  if [ "$p" = "PROJ-MISSING" ]; then say "  Hook script #$k: a script in the Claude session's folder that isn't in MainVault now"; say "    triggered by: $evs; set in: $srcs"; HOOKFILES="$HOOKFILES-
"; continue; fi
  say "  Hook script #$k: $(show_name "$p")"
  say "    triggered by: $evs; set in: $srcs"
  HOOKFILES="$HOOKFILES$p
"
  if seen "$p"; then say "    described above"; continue; fi
  PROOT=""
  report_script "$p" "    " 1
done; IFS="$DEFIFS"
j=0
IFS="$NL"; for hkl in $IN; do IFS="$DEFIFS"; ev="${hkl%%	*}"; hr="${hkl#*	}"; src="${hr%%	*}"; cmd="${hr#*	}"; # each inline command
  [ -z "$ev" ] && continue
  j=$((j+1)); say "  Inline hook command #$j: triggered by: $ev; set in: $src"
  report_inline "$cmd" "    "
done; IFS="$DEFIFS"
HD="$HOME/.claude/hooks"                          # the user's own hooks folder
if [ -L "$HD" ]; then say "  ~/.claude/hooks is a symlink: not followed (it points into: $(link_loc "$HD"))"
elif [ -d "$HD" ]; then
  ou=0; od=0; DATAF=""                            # scripts no hook runs, other files
  IFS="$NL"; for f in $( { find "$HD" -mindepth 1 -maxdepth 3 \( -type f -o -type l \) -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; # each file in the hooks folder (3 levels; libraries and caches skipped)
    case "$f" in */node_modules/*|*/.venv/*|*/venv/*|*/__pycache__/*|*.pyc|*/.git/*|*/.DS_Store) continue;; esac
    if [ -L "$f" ]; then say "  $(show_name "$f"): a symlink, not followed (it points into: $(link_loc "$f"))"; continue; fi
    if has_script_ending "$f" || is_script "$f"; then
      seen "$f" && continue
      ou=$((ou+1)); k=$((k+1)); say "  Hook script #$k (in ~/.claude/hooks, but no hook setting runs it now): $(show_name "$f")"
      HOOKFILES="$HOOKFILES$f
"
      report_script "$f" "    " 1
    else
      od=$((od+1)); DATAF="$DATAF$f
"
    fi
  done; IFS="$DEFIFS"
  say "  scripts in ~/.claude/hooks that no hook runs: $ou; other files there (logs, state and so on): $od"
  m=0
  IFS="$NL"; for f in $DATAF; do IFS="$DEFIFS";                        # each of those other files
    [ -z "$f" ] && continue
    seen "$f" && continue
    m=$((m+1)); if [ "$m" -gt 30 ]; then continue; fi
    say "  file: $(show_name "$f")"; file_times "$f" "    "
  done; IFS="$DEFIFS"
  [ "$m" -gt 30 ] && say "  ($((m-30)) more files there, not described)"
else
  say "  ~/.claude/hooks: not present"
fi
say ""                                            # blank line

# ----- 4c. Traces of Claude and hook activity at 10:10-10:25 AM -----
say "=== 4c. Traces of Claude and hook activity at 10:10-10:25 AM on Mar 18 (counts only) ==="   # section title
if [ -d "$HOME/.claude" ] && [ ! -L "$HOME/.claude" ]; then
  find "$HOME/.claude" -type f -newermt "$WIN_START" ! -newermt "$WIN_END" -print0 2>/dev/null | tr '\0' '\n' | awk -v h="$HOME/.claude/" '
    BEGIN { split("projects todos shell-snapshots statsig file-history plugins hooks session-env debug ide logs agents skills commands scheduled-tasks plans tasks teams cache backups telemetry downloads state", K, " "); for (i in K) ok[K[i]] = 1 }
    index($0, h) == 1 { r = substr($0, length(h) + 1); f = r; sub(/\/.*/, "", f); if (f == r) f = "(files directly in ~/.claude)"; else if (!(f in ok)) f = "(other folders)"; c[f]++; t++ }
    END { printf "  files under ~/.claude last written 10:10-10:25 AM: %d\n", t; for (f in c) printf "    %s: %d\n", f, c[f] }'
else
  say "  ~/.claude: not present, or a symlink (not followed)"
fi
names=""; nk=0                                    # hook script file names, numbered as in section 4b
IFS="$NL"; for p in $HOOKFILES; do IFS="$DEFIFS"; [ -z "$p" ] && continue; nk=$((nk+1)); b="${p##*/}"; [ "$p" = "-" ] && b=""; names="$names$b|"; done; IFS="$DEFIFS"
mins=""; for mm in 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25; do mins="$mins
2026-03-18T10:$mm
2026-03-18 10:$mm"; done
for m in $(utc_minutes "$WS_E" "$WE_E"); do mins="$mins
$m"; done
mins="${mins#?}"                                  # the window's minutes, in local and UTC forms
tl=0; hl=0; nf=0; per=""                          # lines in window, lines in window that mention "hook", files read
IFS="$NL"; for t in $( { find "$HOME/.claude/projects" "$HOME/.claude/debug" -type f \( -name '*.jsonl' -o -name '*.txt' -o -name '*.log' \) -newermt "$WIN_START" -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$t" in *"$SOH"*) t="$(printf '%s' "$t" | tr '\001' '\n')";; esac; # transcripts and debug logs written since 10:10 AM on Mar 18
  nf=$((nf+1))
  out="$(grep -F -- "$mins" "$t" 2>/dev/null | HN="$names" awk '
    BEGIN { n = split(ENVIRON["HN"], N, "|") }
    function named(s, nm,   p, q, b) { q = s                    # true if nm appears as a whole file name (not inside a longer name)
      while ((p = index(q, nm)) > 0) { b = (p > 1) ? substr(q, p - 1, 1) : ""; if (b !~ /[A-Za-z0-9_.-]/) return 1; q = substr(q, p + 1) }
      return 0 }
    { tl++; if (tolower($0) ~ /hook/) hl++; for (i = 1; i < n; i++) if (N[i] != "" && named($0, N[i])) c[i]++ }
    END { printf "%d %d", tl, hl; for (i = 1; i < n; i++) printf " %d", c[i] + 0 }')"   # names ends with |, so the last split part is empty
  set -- $out; tl=$((tl + ${1:-0})); hl=$((hl + ${2:-0})); shift 2
  i=0; np=""; for v in "$@"; do i=$((i+1)); pv="$(printf '%s\n' "$per" | sed -n "${i}p")"; np="$np$(( ${pv:-0} + v ))
"; done; per="$np"
done; IFS="$DEFIFS"
say "  transcript and debug files read: $nf; their lines dated 10:10-10:25 AM: $tl; of those, lines that mention a hook: $hl"
i=0
IFS="$NL"; for v in $per; do IFS="$DEFIFS"; [ -z "$v" ] && continue; i=$((i+1)); say "    lines dated 10:10-10:25 AM that name hook script #$i's file: $v"; done; IFS="$DEFIFS"
say "  (Hook script numbers match section 4b. Transcript formats are not documented, so a 0 here is weak evidence.)"
say ""                                            # blank line

# ----- 5. Claude activity in the window -----
say "=== 5. Claude sessions active in the window (counts only) ===" # section title
P="$HOME/.claude/projects"                        # where Claude Code keeps session transcripts, including Desktop and Cowork ones (Claude Code docs)
if [ -d "$P" ]; then                              # if that folder exists:
  us="$(to_epoch "$WIN_START")"; ue="$(to_epoch "$WIN_END")"   # the window in seconds
  pats=""                                         # the window's minutes in UTC, as text to look for
  for m in $(utc_minutes "$us" "$ue"); do pats="$pats
\"$m"; done                                       # one line each, like "2026-03-18T16:17 (a quote, then the time)
  pats="${pats#?}"                                # drop the first empty line
  all=0; cdy=0                                    # transcripts with an entry in the window: all projects, MainVault projects
  if [ -n "$pats" ]; then                         # only if the times worked out
    IFS="$NL"; for t in $( { find "$P" -name '*.jsonl' -type f -newermt "$WIN_START" -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$t" in *"$SOH"*) t="$(printf '%s' "$t" | tr '\001' '\n')";; esac; # each transcript last written at or after 10:10 AM
      if grep -qF -- "$pats" "$t" 2>/dev/null; then   # does it hold a timestamp from the window? (yes/no only)
        all=$((all+1))                            # count it
        case "$t" in "$P"/*MainVault*) cdy=$((cdy+1));; esac   # project folders are named after the folder path
      fi                                          # end of the check
    done; IFS="$DEFIFS"
    say "  Claude Code transcripts with an entry between 10:10 and 10:25 AM (all projects): $all"   # print the count
    say "  ...of those, in a project whose folder path contains MainVault: $cdy"   # print the count
    say "  (A session counts even if it kept going after 10:25. Timestamps are matched as UTC text; the format is assumed, not confirmed.)"
  else                                            # the time conversion failed
    say "  Claude Code transcripts: could not work out the window's times, SKIPPED"
  fi                                              # end of that part
else                                              # no transcripts folder
  say "  Claude Code transcripts folder: not present"
fi                                                # end of that part
say "  Claude Code edit snapshots (file-history) last written in window: $(in_window "$HOME/.claude/file-history" m "$WIN_START" "$WIN_END" -type f)"   # snapshots are written once, so last write = when made
ST="$HOME/.claude/scheduled-tasks"                # where Claude Desktop keeps local scheduled tasks (Claude Code docs)
if [ -d "$ST" ]; then                             # if it exists:
  say "  Claude Desktop local scheduled tasks on disk: $(find "$ST" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null | count0)"   # counted, not named
  say "  (Their schedules are not stored on disk. Check the app's Scheduled page; a missed run can catch up at an odd time.)"
else                                              # none
  say "  Claude Desktop local scheduled tasks folder: not present"
fi                                                # end of that part
say ""                                            # blank line

# ----- 6. launchd (background jobs) -----
say "=== 6. launchd background jobs (labels shown only for jobs that look related, could fire at 10:17, or run bash, open or another script runner) ==="   # section title
LLF=""; [ "$OS" = "Darwin" ] && LLF="$(launchctl list 2>/dev/null)"   # loaded jobs with their process numbers, kept in memory only (never printed)
for LD in "$HOME/Library/LaunchAgents" "/Library/LaunchAgents" "/Library/LaunchDaemons"; do   # the three usual job folders
  case "$LD" in "$HOME"*) where="<home>/Library/LaunchAgents";; *) where="$LD";; esac   # a short name to show (no user name)
  if [ ! -d "$LD" ]; then say "  $where: not present"; continue; fi   # folder missing
  tot=0; shown=0                                  # how many job files, and how many we show
  IFS="$NL"; for f in $( { find "$LD" -mindepth 1 -maxdepth 1 -name '*.plist' -print0 2>/dev/null; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; # each .plist job file
    tot=$((tot+1))                                # count it
    txt=""; [ "$OS" = "Darwin" ] && txt="$(plutil -p "$f" 2>/dev/null)"   # readable form, kept in memory only (plutil -p prints; it does not edit)
    [ -z "$txt" ] && txt="$(tr -d '\000' < "$f" 2>/dev/null)"           # fallback: the raw text, kept in memory only
    one="$(printf '%s' "$txt" | tr '\n\t' '  ')"  # the same text on one line, so key and value sit together
    vault=no; printf '%s' "$one" | grep -Eqi 'MainVault|Nbox/|notesapp|Mobile Documents|claude|vendorco' && vault=yes   # does it mention the vault or Claude?
    h10=no;   printf '%s' "$one" | grep -Eq '"Hour"[[:space:]]*=>[[:space:]]*10([^0-9]|$)|<key>Hour</key>[[:space:]]*<integer>10<' && h10=yes   # does it run in the 10 AM hour?
    m17=no;   printf '%s' "$one" | grep -Eq '"Minute"[[:space:]]*=>[[:space:]]*17([^0-9]|$)|<key>Minute</key>[[:space:]]*<integer>17<' && m17=yes   # does it run at minute 17?
    wp=no;    printf '%s' "$one" | grep -Eq 'WatchPaths|QueueDirectories' && wp=yes                     # does it start when a folder changes?
    cal=no;   printf '%s' "$one" | grep -q 'StartCalendarInterval' && cal=yes                           # does it run on a calendar schedule?
    intv=no;  printf '%s' "$one" | grep -q 'StartInterval' && intv=yes                                  # does it repeat every N seconds?
    ral=no;   printf '%s' "$one" | grep -Eq '"RunAtLoad"[[:space:]]*=>[[:space:]]*(1|true)|<key>RunAtLoad</key>[[:space:]]*<true/>|KeepAlive' && ral=yes   # does it start at login or stay running?
    new=no;   [ "$BIRTH" = yes ] && [ "$(in_window "$f" B "2026-03-01 00:00:00" "2026-03-19 23:59:59" -maxdepth 0)" -gt 0 ] && new=yes   # was the job file created this month?
    pa="$(plist_args "$txt")"                     # the program and its arguments, kept in memory only
    rn="$(runner_of "$(printf '%s\n' "$pa" | head -1)")"   # bash, open, python3 and so on (fixed list), or nothing
    if [ "$vault" = yes ] || [ "$h10" = yes ] || [ "$m17" = yes ] || [ "$wp" = yes ] || [ "$intv" = yes ] || [ -n "$rn" ]; then   # show jobs that look related, could fire at 10:17, or run a script runner
      lab=""; [ "$OS" = "Darwin" ] && lab="$(plutil -extract Label raw -o - "$f" 2>/dev/null)"   # just the job's label, printed to the script
      if [ -z "$lab" ]; then                      # no plutil answer: take the Label from the XML text itself
        lab="$(printf '%s' "$one" | sed -n 's|.*<key>Label</key>[[:space:]]*<string>\([^<]*\)</string>.*|\1|p' | head -1)"
      fi                                          # end of that fallback
      rawlab="$lab"                               # the label as written, used only to look up its state
      if [ -n "$lab" ]; then lab="$(safe_label "$lab")"; else lab="(label not readable)"; fi   # hide risky parts; never use the file name
      say "  [$where] label: $lab"                # the label
      say "      mentions vault/Notesapp/CloudSync/Claude: $vault; 10 AM hour: $h10; minute 17: $m17; watches folders: $wp; calendar schedule: $cal; repeat interval: $intv; at login/kept running: $ral; file created since Mar 1: $new"
      printf '%s' "$txt" | script_refs            # which Nbox/Scripts files it runs
      if [ -n "$rawlab" ]; then say "      $(job_state "$rawlab")"; fi   # loaded and running now?
      if [ -n "$rn" ]; then say "      runs: $rn"; describe_runner "$pa" "$rn" "      "; fi   # what the bash/open/... job does
      shown=$((shown+1))                          # count it as shown
    fi                                            # end of the show-or-not choice
  done; IFS="$DEFIFS"
  say "  $where: $tot job files, $shown look related and are shown, $((tot - shown)) others only counted"   # totals for this folder
done                                              # end of the folder loop
if [ "$OS" = "Darwin" ]; then                     # on a Mac only:
  np=0                                            # shell processes started directly by launchd
  IFS="$NL"; for psl in $(ps -axo pid=,ppid=,comm= 2>/dev/null); do IFS="$DEFIFS"   # each running process: number, parent, program (args are not read here)
    set -- $psl; pid="$1"; ppid="$2"; shift 2; comm="$*"
    [ "$ppid" = "1" ] || continue                 # only those started directly by launchd
    case "${comm##*/}" in bash|sh|zsh) ;; *) continue;; esac
    np=$((np+1))
    jl="$(printf '%s\n' "$LLF" | awk -F'\t' -v p="$pid" 'NR > 1 && $1 == p { print $3; exit }')"   # the job that started it, if it is yours
    if [ -n "$jl" ]; then say "  Running shell #$np (${comm##*/}): started by job $(safe_label "$jl")"; else say "  Running shell #$np (${comm##*/}): no job of yours lists it (it may be a system job)"; fi
    args="$(ps -o args= -p "$pid" 2>/dev/null)"   # its command line, kept in memory only
    rest="${args#* }"; [ "$rest" = "$args" ] && rest=""   # everything after the program
    case "$rest" in
      "-c "*) say "      runs an inline command (not shown):"; report_inline "${rest#-c }" "        ";;   # everything after -c is the command
      *) pa2="$(printf '%s\n' "${comm##*/}"; if [ -n "$rest" ] && [ -e "$rest" ]; then printf '%s\n' "$rest"; else cmd_tokens "$rest"; fi)"   # program and arguments
         describe_runner "$pa2" "${comm##*/}" "      ";;
    esac
  done; IFS="$DEFIFS"
  say "  Shell processes running now that launchd started directly: $np"
  ll="$(launchctl list 2>/dev/null | awk 'NR > 1 { print $3 }')"   # labels of loaded jobs, kept in memory only (never printed)
  say "  Loaded jobs right now: $(printf '%s\n' "$ll" | grep -c .) total; mentioning claude or vendorco: $(printf '%s\n' "$ll" | grep -Eic 'claude|vendorco'); notesapp: $(printf '%s\n' "$ll" | grep -ic 'notesapp'); nbox: $(printf '%s\n' "$ll" | grep -ic 'nbox')"   # counts only
fi                                                # end of the Mac-only part
say ""                                            # blank line

# ----- 7. cron -----
say "=== 7. cron ==="                             # section title
ct="$(crontab -l 2>/dev/null)"                    # your cron list, kept in memory only (crontab -l only displays, Apple crontab.1)
jobs="$(printf '%s\n' "$ct" | awk '$0 ~ /^[[:space:]]*(#|$)/ { next } $1 ~ /=/ { next } { c++ } END { print c + 0 }')"   # real job lines (not comments, blanks or NAME=value settings)
say "  cron jobs for you: $jobs"                  # print the count
say "  any mention the vault/Notesapp/CloudSync/Claude: $(yn sh -c 'printf "%s" "$1" | grep -Eqi "MainVault|Nbox/|notesapp|Mobile Documents|claude"' _ "$ct")"   # yes/no only
# Could a job run at 10:17? Check the minute field against 17 and the hour field against 16,
# understanding *, */n, a-b, a-b/n and lists. Lines starting with @ (like @hourly) never run at 10:17.
c1017="$(printf '%s\n' "$ct" | awk '
  function hit(field, val,   n, parts, i, r, a, b, step, sl, dash) {   # does one cron field allow this value?
    n = split(field, parts, ",")                  # a list like 5,17,30
    for (i = 1; i <= n; i++) {                    # check each item
      r = parts[i]; step = 1; sl = index(r, "/")  # look for a /step
      if (sl) { step = substr(r, sl + 1) + 0; r = substr(r, 1, sl - 1) }   # split off the step
      dash = index(r, "-")                        # look for a range
      if (r == "*") { a = 0; b = 99 }             # any value
      else if (dash) { a = substr(r, 1, dash - 1) + 0; b = substr(r, dash + 1) + 0 }   # a range a-b
      else { a = r + 0; if (sl) b = 99; else b = a }   # one value, or "from a, every step"
      if (step < 1) step = 1                      # guard against a zero step
      if (val >= a && val <= b && ((val - a) % step) == 0) return 1   # the value is allowed
    }
    return 0                                      # no item allows it
  }
  $0 ~ /^[[:space:]]*(#|$)/ { next }              # skip comments and blank lines
  $1 ~ /=/ { next }                               # skip NAME=value settings
  $1 ~ /^@/ { next }                              # @hourly, @daily and so on never fire at 10:17
  hit($1, 17) && hit($2, 10) { c++ }              # minute 17 and hour 10 both allowed
  END { print ((c > 0) ? "yes" : "no") }')"       # yes or no only
say "  any could run at 10:17 (minute and hour fields checked): $c1017"   # print the answer
printf '%s' "$ct" | script_refs                   # which Nbox/Scripts files cron runs
say "  /etc/crontab exists: $(yn test -s /etc/crontab)"   # the system-wide cron file
say ""                                            # blank line

# ----- 8. Notesapp -----
say "=== 8. Notesapp plugins ==="                 # section title
CP="$VAULT/.notesapp/community-plugins.json"      # Notesapp's list of enabled community plugins
if ! ancestors_ok ".notesapp/community-plugins.json"; then   # the .notesapp folder is CloudSync-only or a symlink
  SKIPS=$((SKIPS+1)); say "  .notesapp folder: CloudSync-only or a symlink, not looked in (INCOMPLETE)"
elif can_read "$CP"; then                         # only if it is downloaded and readable
  cpt="$(tr -d '\000' < "$CP")"                   # the list, kept in memory only
  tot="$(printf '%s' "$cpt" | grep -Eo '"[^"]+"' | wc -l | tr -d ' ')"   # how many plugin IDs it holds
  say "  community plugins enabled: $tot"         # print the count
  for id in $OBS_IDS; do                          # each ID on our fixed list
    if printf '%s' "$cpt" | grep -q "\"$id\""; then say "    enabled: $id"; fi   # print it if enabled
  done                                            # end of the ID loop
  GD="$VAULT/.notesapp/plugins/notesapp-git/data.json"   # notesapp-git's settings file
  if ! ancestors_ok ".notesapp/plugins/notesapp-git/data.json"; then   # a folder on the way is CloudSync-only
    [ -d "$VAULT/.notesapp/plugins" ] && say "    plugin settings folders: CloudSync-only or a symlink, not looked in"
  elif can_read "$GD"; then                       # notesapp-git timers: print only whether each is on
    for k in autoSaveInterval autoPushInterval autoPullInterval autoBackupAfterFileChange; do   # each timer setting
      on="$(grep -Eo "\"$k\"[[:space:]]*:[[:space:]]*([0-9]+|true|false)" "$GD" | grep -Eo '([0-9]+|true|false)$' | head -1)"   # its number or true/false, in memory
      case "$on" in ''|0|false) v=no;; *) v=yes;; esac   # turn that into yes/no
      say "    notesapp-git $k is on: $v"         # print yes/no only
    done                                          # end of the timer loop
  elif [ -e "$GD" ]; then                         # present but CloudSync-only or blocked
    is_dataless "$GD" && SKIPS=$((SKIPS+1))       # count it as skipped if CloudSync-only
    say "    notesapp-git settings: CloudSync-only or unreadable, SKIPPED"
  fi                                              # end of the notesapp-git part
elif [ -e "$CP" ]; then                           # present but CloudSync-only or blocked
  is_dataless "$CP" && SKIPS=$((SKIPS+1))         # count it as skipped if CloudSync-only
  say "  plugin list: CloudSync-only or unreadable, SKIPPED"
else                                              # no list at all
  say "  plugin list: not present (no community plugins)"
fi                                                # end of that part
say "  Notesapp settings files last written in window: $(vfiles "$VAULT/.notesapp" -newermt "$WIN_START" ! -newermt "$WIN_END" | count0)"   # downloaded folders only; LAST write in the window
if ancestors_ok ".notesapp/workspace.json" && [ -e "$VAULT/.notesapp/workspace.json" ]; then # Notesapp's layout file
  say "  Notesapp workspace file last saved: $(mtime_of "$VAULT/.notesapp/workspace.json") (Notesapp saves it often, so this can't show whether the app was open at 10:17)"
fi                                                # end of that part
say ""                                            # blank line

# ----- 9. Your scripts that touch the seven folders -----
say "=== 9. Scripts under Nbox/Scripts that mention the seven folders ==="   # section title
say "  (Each line: the script's path, which folder names it mentions, and whether it deletes, moves or writes files. Rough text match.)"
SD="$VAULT/Nbox/Scripts"; ns=0; skipped=0; priv=0        # the scripts folder; how many listed; how many skipped
IFS="$NL"; for f in $( { vfiles "$SD"; } | lines0 ); do IFS="$DEFIFS"; case "$f" in *"$SOH"*) f="$(printf '%s' "$f" | tr '\001' '\n')";; esac; # each file under Nbox/Scripts (find does not follow symlinks)
  case "$f" in */.venv/*|*/node_modules/*|*/__pycache__/*) continue;; esac   # skip installed libraries and caches
  rel="${f#"$VAULT"/}"                            # the path inside the vault (starts with Nbox/Scripts/)
  if private_path "$rel"; then priv=$((priv+1)); continue; fi   # a private-looking name: never opened (counted)
  has_symlink "$rel" && continue                  # never go through a shortcut (symlink)
  if has_script_ending "$f"; then                # a script by its ending (any case):
    if ! can_read "$f"; then skipped=$((skipped+1)); is_dataless "$f" && SKIPS=$((SKIPS+1)); continue; fi   # skip and count if CloudSync-only or blocked
  else                                            # otherwise:
    is_script "$f" || continue                    # only a file whose first line starts with #! (never a note, any case)
  fi                                              # end of the script check
  hits=""                                         # which of our fixed folder words it mentions
  for w in "Backups" "Sweeps" "Library/Kit" "job-beta" "job-gamma" "job-alpha" "Nbox/Scripts"; do   # each fixed word
    grep -qF -- "$w" "$f" 2>/dev/null && hits="$hits, $w"   # yes/no per word; the script's text is never printed
  done                                            # end of the word loop
  [ -z "$hits" ] && continue                      # mentions none of them: skip
  del=no; grep -Eq 'rm -|rm "|rmtree|os\.remove|os\.unlink|unlink\(|\.unlink|fs\.rm|rmSync|rmdir|trash' "$f" && del=yes   # signs of deleting
  mv=no;  grep -Eq '(^|[[:space:];|&])mv |os\.rename|os\.replace|shutil\.move|renameSync|\.rename\(' "$f" && mv=yes          # signs of moving or renaming
  wr=no;  grep -Eq 'mktemp|tempfile|NamedTemporaryFile|writeFile|open\([^)]*["'"'"'][wa]|> *"|>> *"' "$f" && wr=yes          # signs of writing or temp files
  say "  $(safe_path "$rel")"                     # the script's path, with risky parts hidden
  say "      mentions:${hits#,}; deletes: $del; moves/renames: $mv; writes/temp files: $wr"   # fixed words and yes/no only
  ns=$((ns+1))                                    # count it as listed
done; IFS="$DEFIFS"                            # files in downloaded folders under Nbox/Scripts only
say "  scripts listed: $ns; scripts skipped because CloudSync-only or unreadable: $skipped; files with a private-looking name, not opened: $priv"   # totals
say ""                                            # blank line

say "=== Completeness: $SKIPS check(s) were skipped because files or folders are CloudSync-only, symlinked or have a private-looking name. ==="   # closing completeness line
if [ "$SKIPS" -gt 0 ]; then                       # some were skipped
  say "This answer is INCOMPLETE. Downloading those files is a separate step for you to decide."
fi                                                # end of that part
say "=== Done. Nothing was changed and nothing was saved. ==="     # closing line
}                                                 # end of main

# ---------- run ----------

# Safety net: every line is checked on its way to the screen. A line that looks
# like a key or token is replaced with a notice, and control characters are removed.
safety_filter() {
  local line at="" done=no                        # private variables: the last step title seen, and whether the end was reached
  local t0                                        # when the current wait started
  while :; do                                     # one line at a time, shown as soon as it arrives (no buffering program in between)
    t0=$SECONDS
    if ! IFS= read -r -t 3 line; then             # nothing for 4 seconds, or the end of the output
      if [ $((SECONDS - t0)) -ge 2 ]; then echo "  (still working, ${SECONDS} s so far)"; continue; fi   # a long wait: show a sign of life
      break                                       # an immediate "no more lines": the checks have ended
    fi
    line="${line//[[:cntrl:]]/}"                  # remove control characters (they could move the cursor or fake lines)
    case "$line" in "=== Done. "*) done=yes;; "=== "*) at="$line";; esac   # remember where the checks are
    if printf '%s' "$line" | grep -Eq "$BAD" || printf '%s' "$line" | grep -Eqi "$PRIV"; then  # if the line looks like it holds a secret or a private word
      echo "  [one line withheld by the safety filter]"   # show a notice instead
    else                                          # otherwise
      printf '%s\n' "$line"                       # show the line
    fi                                            # end of the choice
  done                                            # end of the line loop
  if [ "$done" != yes ]; then at="${at#=== }"; echo "=== The checks ended early. Last step started: ${at% ===} ==="; fi   # (no exit trap: on bash 3.2 a trap after a crash can hang)
}                                                 # end of safety_filter

# err_digest: read error messages and print only the script line number and a fixed kind of error.
# The message itself is never printed, since it can name files. At most 20 are shown; the rest are counted.
err_digest() {
  local e ln cls n=0                              # private variables
  while IFS= read -r e; do                        # one error message at a time
    n=$((n+1)); [ "$n" -gt 20 ] && continue       # show at most 20
    ln="$(printf '%s' "$e" | grep -Eo 'line [0-9]+' | head -1)"   # the script line number, if the message has one
    case "$e" in                                  # sort it into a fixed kind
      *"syntax error"*) cls="syntax error";;
      *"command not found"*) cls="command not found";;
      *"Operation not permitted"*) cls="operation not permitted (macOS privacy setting)";;
      *"Permission denied"*) cls="permission denied";;
      *"Resource temporarily unavailable"*|*fork*) cls="could not start a program";;
      *"bad substitution"*) cls="bad substitution";;
      *"integer expression expected"*) cls="a number was expected";;
      *"No such file"*) cls="no such file";;
      *"illegal option"*|*"invalid option"*|*"unknown primary"*|*"usage:"*) cls="a tool rejected an option";;
      *) cls="other error";;
    esac
    echo "  [error at script ${ln:-line unknown}: $cls]"   # fixed words and a number only
  done
  [ "$n" -gt 20 ] && echo "  [$((n-20)) more errors not shown]"   # the rest, counted
}

main | safety_filter                              # run the checks (error messages go through err_digest)
st="${PIPESTATUS[0]}"                             # how the checks ended
if [ "$st" -ne 0 ]; then                          # not a normal ending
  if [ "$st" -gt 128 ]; then echo "=== The checks were stopped by the system (exit status $st, signal $((st-128))). ==="; else echo "=== The checks ended with exit status $st. ==="; fi
fi
