#!/bin/bash
# hooks-check-v4.sh  (v4, 2026-12-13)  READ-ONLY static check of Claude Code user hooks.
# For each file in ~/.claude/hooks it reports yes/no/counts about WHAT THE TEXT OF THE SCRIPT SAYS.
#   - It never runs, sources or imports a hook. It only greps them (grep -c / grep -q).
#   - It never prints file contents, note names, paths, keys or tokens: only fixed words and numbers.
#   - It writes nothing: no files, no temp files, no here-docs, no process substitution.
#   - It sends nothing anywhere. Output goes to your terminal only.
# Usage:  bash hooks-check-v4.sh                         (Section A only: ~/.claude/hooks)
#         bash hooks-check-v4.sh "" /path/to/Nbox/Scripts  (also Section B: the two old jobs; "" = default hooks folder)
#         bash hooks-check-v4.sh /some/dir [scripts-dir]   (test use: another hooks folder)
# Section B (only if you give the Scripts folder): reads the two job folders there, never runs them, never
#   downloads CloudSync-only (dataless) files (they are skipped and counted), prints counts and yes/no only.
# Everything below is INFERRED from script text. A "no" means the pattern wasn't found, not proof.
# The last line must be "=== Done." If it is missing, the check stopped early: tell Claude.

export LC_ALL=C
LINE='------------------------------------------------------------'
say() { printf '%s\n' "$1"; }

say "=== hooks-check-v4: read-only, static (no hook is run). Started. ==="
say "bash version: ${BASH_VERSION:-unknown}"

HD="${1:-$HOME/.claude/hooks}"
SD="${2:-}"
# Terminal adds a trailing slash when you drag in a folder: remove trailing slashes (but keep a lone "/")
while [ "${#HD}" -gt 1 ] && [ "${HD%/}" != "$HD" ]; do HD="${HD%/}"; done
while [ "${#SD}" -gt 1 ] && [ "${SD%/}" != "$SD" ]; do SD="${SD%/}"; done
NL='
'
if [ -z "$HD" ] || [ ! -d "$HD" ]; then
  say "hooks folder found: no (Section A has nothing to check)"
  PARENT="$HOME/.claude"; HD="/nonexistent-hooks-folder-$$"
else
  say "hooks folder found: yes"
  PARENT=$(dirname "$HD")
fi
SET="$PARENT/settings.json"
if [ -f "$SET" ]; then
  say "settings.json found: yes; lines mentioning a command: $(grep -a -c -e '"command"' "$SET")"
  HAVESET=yes
else
  say "settings.json found: no"
  HAVESET=no
fi
PLUG="$PARENT/plugins"
if [ -d "$PLUG" ]; then
  say "plugin hook files (hooks.json) under plugins, depth<=6: $(find "$PLUG" -maxdepth 6 -name hooks.json -type f | wc -l | tr -d ' ')"
else
  say "plugins folder found: no"
fi

# --- pattern pieces (ERE; no \b because BSD and GNU grep differ) ---
WS='(^|[^A-Za-z0-9_])'
WE='([^A-Za-z0-9_]|$)'
# writes
W_PY="open\\(.*,[[:space:]]*[\"'](w|a|x)[+b]*[\"']|mode[[:space:]]*=[[:space:]]*[\"'](w|a|x)|\\.write\\(|write_text|write_bytes|writelines|shutil\\.(copy|move|rmtree)|os\\.(rename|replace|remove|unlink|makedirs|mkdir|symlink)|\\.mkdir\\(|\\.touch\\(|\\.unlink\\(|json\\.dump\\(|pickle\\.dump|FileHandler|basicConfig"
W_SH="${WS}(tee|cp|mv|rm|mkdir|touch|dd|ln|install)[[:space:]]|sed[[:space:]]+-i|>>?[[:space:]]*[\"']?[\$~/.A-Za-z_]"
# reads
R_PY="open\\(|read_text|read_bytes|glob|os\\.walk|listdir|scandir|iterdir|rglob|\\.read\\("
R_SH="${WS}(cat|grep|find|head|tail|ls|sed|awk|wc|jq|while read)${WE}|<[[:space:]]*[\"']?[\$~/.A-Za-z_]"
# destination categories
C_VAULT="MainVault|SideVault|Notesapp|notesapp|\\.notesapp|[Vv]ault|Mobile Documents|CloudDocs|CloudSync|\\.md([^A-Za-z0-9_]|$)"
C_CLAUDE="\\.claude|CLAUDE_"
C_TEMP="/tmp|/var/folders|tempfile|TMPDIR|mktemp|\\\$\\{?TMP"
C_PROJ="CLAUDE_PROJECT_DIR|cwd|getcwd|\\\$PWD|${WS}pwd${WE}"
C_NET_STRONG="${WS}(curl|wget|nc|ssh|scp|rsync|ftp)[[:space:]]|requests\\.|urllib|httpx|http\\.client|socket|aiohttp|urlopen|webhook|ntfy|pushover"
C_NET_URL="https?://"
C_BG="nohup|disown|setsid|Popen|start_new_session|&[[:space:]]*\$|&[[:space:]]*;"
C_EXEC="subprocess|os\\.system|os\\.popen|os\\.exec|osascript|${WS}(open|launchctl|crontab)[[:space:]]"
C_DYN="${WS}(eval|exec)[[:space:]]*\\(|${WS}eval[[:space:]]|base64|__import__|importlib|compile\\("
C_STDIN="sys\\.stdin|input\\(\\)|read -r|\\\$\\(cat\\)|${WS}jq${WE}"
C_TRANS="transcript"
JOBRE="sidevault-backup|archive-to-sidevault"
C_OTHERHOME="Library/|Desktop|Documents|Downloads"

# n = number of matching lines in file $1 for regex $2
cnt() { n=$(grep -a -E -c -e "$2" "$1"); case "$n" in ''|*[!0-9]*) n=0;; esac; }
yn() { if [ "$1" -gt 0 ]; then printf 'yes'; else printf 'no'; fi; }
# tri-state: "same-line" if a (non-comment) op line also matches category; "mention-only" if category only appears elsewhere; else "no".
# Comment lines and redirects to /dev/null or file descriptors (2>&1, >&2) are removed first, so they cannot count as writes.
# args: file opregex catregex   (uses $TYPE)
tri() {
  local f="$1" op="$2" cat="$3" a b
  if [ "$TYPE" = python ]; then
    a=$(grep -a -v -e '^[[:space:]]*#' -e 'sys\.std' "$f" | grep -a -E -e "$op" | grep -a -E -c -e "$cat")
    b=$(grep -a -v -e '^[[:space:]]*#' "$f" | grep -a -E -c -e "$cat")
  else
    a=$(grep -a -v -e '^[[:space:]]*#' "$f" | sed -e 's#[0-9]*>>*[[:space:]]*/dev/null##g' -e 's#[0-9]*>&[0-9-]*##g' | grep -a -E -e "$op" | grep -a -E -c -e "$cat")
    b=$(grep -a -v -e '^[[:space:]]*#' "$f" | grep -a -E -c -e "$cat")
  fi
  case "$a" in ''|*[!0-9]*) a=0;; esac
  case "$b" in ''|*[!0-9]*) b=0;; esac
  if [ "$a" -gt 0 ]; then printf 'same-line'; elif [ "$b" -gt 0 ]; then printf 'mention-only'; else printf 'no'; fi
}

TOTAL=0; SCANNED=0; SKIPPED=0
T_MJ=0; T_WRITE=0; T_NET=0; T_VAULTW=0; T_VAULTR=0; T_BG=0; T_UNREG=0
i=0
say "$LINE"
for f in "$HD"/* "$HD"/.[!.]*; do
  [ -e "$f" ] || [ -L "$f" ] || continue
  TOTAL=$((TOTAL+1))
  [ -d "$f" ] && { SKIPPED=$((SKIPPED+1)); continue; }
  i=$((i+1))
  b=$(basename "$f")
  case "$b" in *"$NL"*) NM="(name withheld)";; *)
  if printf '%s\n' "$b" | grep -E -q '^[a-z]{1,14}([-_][a-z0-9]{1,14})*\.(py|sh)$'; then NM="$b"; else NM="(name withheld)"; fi;; esac
  say "Hook #$i: $NM"
  if [ -L "$f" ]; then
    # target must stay inside the hooks folder, else it is not scanned
    tgt=$(readlink "$f")
    case "$tgt" in
      /*) say "  symlink: yes; points inside hooks folder: no (not scanned)"; SKIPPED=$((SKIPPED+1)); say "$LINE"; continue;;
      *../*) say "  symlink: yes; points inside hooks folder: no (not scanned)"; SKIPPED=$((SKIPPED+1)); say "$LINE"; continue;;
    esac
    if [ -L "$HD/$tgt" ] || [ ! -f "$HD/$tgt" ]; then say "  symlink: yes; points inside hooks folder: no (target is another link or not a plain file; not scanned)"; SKIPPED=$((SKIPPED+1)); say "$LINE"; continue; fi
    say "  symlink: yes; points inside hooks folder: yes"
  fi
  if [ ! -f "$f" ] || [ ! -r "$f" ]; then say "  scanned: no (not a readable file)"; SKIPPED=$((SKIPPED+1)); say "$LINE"; continue; fi
  sz=$(wc -c < "$f" | tr -d ' ')
  if [ "$sz" -gt 2000000 ]; then say "  scanned: no (larger than 2 MB)"; SKIPPED=$((SKIPPED+1)); say "$LINE"; continue; fi
  nonul=$(tr -d '\000' < "$f" | wc -c | tr -d ' ')
  if [ "$nonul" != "$sz" ]; then   # file contains NUL bytes = binary
    say "  scanned: no (looks like a binary file)"; SKIPPED=$((SKIPPED+1)); say "$LINE"; continue
  fi
  SCANNED=$((SCANNED+1))
  # type: python, shell or other (extension, then first line)
  first=$(head -n 1 "$f")
  case "$b" in
    *.py) TYPE=python;;
    *.sh) TYPE=shell;;
    *) if printf '%s\n' "$first" | grep -q -e python; then TYPE=python; elif printf '%s\n' "$first" | grep -q -e 'sh'; then TYPE=shell; else TYPE=other; fi;;
  esac
  first=
  if [ "$TYPE" = python ]; then WRE="$W_PY"; RRE="$R_PY"; else WRE="$W_SH"; RRE="$R_SH"; fi
  [ "$TYPE" = other ] && { WRE="$W_SH"; RRE="$R_SH"; }
  # strip redirects to /dev/null and to file descriptors from the shell write test
  if [ "$TYPE" != python ]; then
    w=$(grep -a -v -e '^[[:space:]]*#' "$f" | sed -e 's#[0-9]*>>*[[:space:]]*/dev/null##g' -e 's#[0-9]*>&[0-9-]*##g' | grep -a -E -c -e "$WRE")
  else
    w=$(grep -a -v -e 'sys\.std' "$f" | grep -a -E -c -e "$WRE")
  fi
  case "$w" in ''|*[!0-9]*) w=0;; esac
  WR=$(yn "$w")
  cnt "$f" "$C_NET_STRONG"; NS=$(yn "$n")
  cnt "$f" "$C_NET_URL"; NU=$(yn "$n")
  cnt "$f" "$C_BG"; BG=$(yn "$n")
  cnt "$f" "$C_EXEC"; EX=$(yn "$n")
  cnt "$f" "$C_DYN"; DY=$(yn "$n")
  cnt "$f" "$C_STDIN"; SI=$(yn "$n")
  cnt "$f" "$C_TRANS"; TR=$(yn "$n")
  cnt "$f" "$C_TEMP"; TM=$(yn "$n")
  cnt "$f" "$C_CLAUDE"; CL=$(yn "$n")
  cnt "$f" "$C_PROJ"; PJ=$(yn "$n")
  cnt "$f" "$C_OTHERHOME"; OH=$(yn "$n")
  if [ "$HAVESET" = yes ]; then
    r=$(grep -a -c -F -e "$b" "$SET"); case "$r" in ''|*[!0-9]*) r=0;; esac
    if [ "$r" -gt 0 ]; then REG=yes; else REG=no; T_UNREG=$((T_UNREG+1)); fi
  else REG=unknown; fi
  say "  type: $TYPE; registered in settings.json: $REG; script size class: $( [ "$sz" -gt 20000 ] && echo large || echo small )"
  # destinations, only meaningful when it writes
  if [ "$WR" = yes ]; then
    if [ "$TYPE" = python ]; then
      DV=$(tri "$f" "$W_PY" "$C_VAULT"); DC=$(tri "$f" "$W_PY" "$C_CLAUDE"); DT=$(tri "$f" "$W_PY" "$C_TEMP"); DP=$(tri "$f" "$W_PY" "$C_PROJ"); DN=$(tri "$f" "$W_PY" "$C_NET_STRONG")
    else
      DV=$(tri "$f" "$W_SH" "$C_VAULT"); DC=$(tri "$f" "$W_SH" "$C_CLAUDE"); DT=$(tri "$f" "$W_SH" "$C_TEMP"); DP=$(tri "$f" "$W_SH" "$C_PROJ"); DN=$(tri "$f" "$W_SH" "$C_NET_STRONG")
    fi
    say "  WRITES files (text pattern): yes"
    say "    where, by category (same-line = write line names it; mention-only = named elsewhere in the script; no):"
    say "      vault or notes (.md/Notesapp/CloudSync words): $DV"
    say "      ~/.claude area: $DC"
    say "      temp folders: $DT"
    say "      current/project folder: $DP"
    case "$DV$DC$DT$DP" in
      *same-line*) say "      destination visible in script text: yes";;
      *) say "      destination visible in script text: no (computed at run time, or in a variable; not resolved by this check)";;
    esac
    T_WRITE=$((T_WRITE+1))
    case "$DV" in same-line) T_VAULTW=$((T_VAULTW+1));; esac
  else
    say "  WRITES files (text pattern): no"
  fi
  # reads vault notes
  RV=$(tri "$f" "$RRE" "$C_VAULT")
  say "  READS vault/note paths (read op + vault/.md words): $RV"
  case "$RV" in same-line) T_VAULTR=$((T_VAULTR+1));; esac
  say "  NETWORK: strong words (curl/wget/requests/socket...): $NS; any http(s):// text: $NU"
  [ "$NS" = yes ] && T_NET=$((T_NET+1))
  say "  starts background process: $BG; runs other programs: $EX; dynamic code (eval/exec/base64): $DY"
  [ "$BG" = yes ] && T_BG=$((T_BG+1))
  cnt "$f" "$JOBRE"; MJ=$(yn "$n"); [ "$MJ" = yes ] && T_MJ=$((T_MJ+1))
  say "  mentions the two old jobs (sidevault-backup / archive-to-sidevault) by name: $MJ"
  say "  reads hook input on stdin: $SI; mentions transcript: $TR; mentions other user folders (Library/Desktop/Documents/Downloads): $OH"
  say "$LINE"
done

# ============================ Section B: the two old jobs ============================
say "$LINE"
say "=== Section B: old jobs sidevault-backup and archive-to-sidevault (read-only; nothing is run) ==="
if [ -z "$SD" ]; then
  say "skipped: no Scripts folder was given as the second argument"
elif [ ! -d "$SD" ]; then
  say "Scripts folder found: no"
else
  say "Scripts folder found: yes"
  OSN=$(uname -s)
  # modified-time window: 2026-03-18 10:17 local time, plus or minus 10 minutes
  if [ "$OSN" = Darwin ]; then TGT=$(date -j -f '%Y-%m-%d %H:%M' '2026-03-18 10:17' +%s); else TGT=$(date -d '2026-03-18 10:17' +%s); fi
  case "$TGT" in ''|*[!0-9]*) say "note: could not compute the 03-18 10:17 AM time; window checks will say unknown"; TGT="";; esac
  mtime_of() { if [ "$OSN" = Darwin ]; then stat -f %m "$1" 2>/dev/null; else stat -c %Y "$1" 2>/dev/null; fi; }
  flags_of() { if [ "$OSN" = Darwin ]; then stat -f %Sf "$1" 2>/dev/null; else printf -- '-'; fi; }
  D_DEL="${WS}(rm|rmdir|unlink|trash)${WE}|find .*-delete|rmtree|os\\.remove|os\\.unlink"
  D_REC="rm -[A-Za-z]*[rR]|rmtree"
  D_MV="${WS}(mv|rsync)[[:space:]]|shutil\\.move|os\\.rename"
  D_CP="${WS}(cp|ditto)[[:space:]]|shutil\\.copy"
  D_QUILL="SideVault"
  D_ICL="CloudSync|Mobile Documents|CloudDocs"
  OLDIFS="$IFS"; NL='
'
  FILT_DATALESS=0
  for j in sidevault-backup archive-to-sidevault; do
    p="$SD/$j"
    if [ -d "$p" ]; then say "job $j: folder found: yes"; KIND=dir
    elif [ -f "$p" ]; then say "job $j: found as a single file: yes"; KIND=file
    else say "job $j: found: no"; continue; fi
    if [ "$KIND" = dir ]; then
      say "  listing files (can take a while on a big folder)..."
      set -f; IFS="$NL"; flist=$(find "$p" -type f 2>/dev/null); FRC=$?; set +f; IFS="$OLDIFS"
      if [ "$FRC" -ne 0 ]; then say "  WARNING: the file listing was refused or incomplete (find exit status $FRC; often a macOS permission prompt for Terminal). Counts for this job may be too low or 0."; fi
    else flist="$p"; fi
    say "  checking files one by one; a progress line prints about every 2 seconds..."
    LASTT=$SECONDS; K=0
    nfiles=0; ndl=0; nunread=0; nbig=0; nsh=0; npy=0; nmd=0; noth=0
    fdel=no; frec=no; fmv=no; fcp=no; fbrea=no; ficl=no; inwin=0; later=0; earlier=0
    set -f; IFS="$NL"
    for f in $flist; do
      IFS="$OLDIFS"
      nfiles=$((nfiles+1)); K=$((K+1))
      if [ $((SECONDS-LASTT)) -ge 2 ]; then LASTT=$SECONDS; say "    ...still working: $K files checked in this job folder"; fi
      case "$f" in *.sh) nsh=$((nsh+1));; *.py) npy=$((npy+1));; *.md) nmd=$((nmd+1));; *) noth=$((noth+1));; esac
      if [ -n "$TGT" ]; then
        m=$(mtime_of "$f")
        case "$m" in ''|*[!0-9]*) :;; *)
          d=$((m-TGT)); [ $d -lt 0 ] && d=$((0-d))
          if [ $d -le 600 ]; then inwin=$((inwin+1)); elif [ $m -gt $TGT ]; then later=$((later+1)); else earlier=$((earlier+1)); fi;; esac
      fi
      fl=$(flags_of "$f")
      case "$fl" in *dataless*) ndl=$((ndl+1)); IFS="$NL"; continue;; esac
      if [ ! -r "$f" ]; then nunread=$((nunread+1)); IFS="$NL"; continue; fi
      sz=$(wc -c < "$f" | tr -d ' ')
      if [ "$sz" -gt 2000000 ]; then nbig=$((nbig+1)); IFS="$NL"; continue; fi
      cnt "$f" "$D_DEL"; [ "$n" -gt 0 ] && fdel=yes
      cnt "$f" "$D_REC"; [ "$n" -gt 0 ] && frec=yes
      cnt "$f" "$D_MV"; [ "$n" -gt 0 ] && fmv=yes
      cnt "$f" "$D_CP"; [ "$n" -gt 0 ] && fcp=yes
      cnt "$f" "$D_QUILL"; [ "$n" -gt 0 ] && fbrea=yes
      cnt "$f" "$D_ICL"; [ "$n" -gt 0 ] && ficl=yes
      IFS="$NL"
    done
    IFS="$OLDIFS"; set +f
    say "  files: $nfiles (.sh $nsh, .py $npy, .md $nmd, other $noth); skipped: CloudSync-only $ndl, unreadable $nunread, over 2 MB $nbig"
    say "  text in readable files: delete commands: $fdel (recursive delete: $frec); move/sync: $fmv; copy: $fcp; word SideVault: $fbrea; CloudSync/Mobile Documents words: $ficl"
    if [ -n "$TGT" ]; then
      fm=$(mtime_of "$p"); d=$((fm-TGT)); [ $d -lt 0 ] && d=$((0-d))
      say "  modified within 10 min of 03-18 10:17 AM: files $inwin; files modified before the window: $earlier; after the window: $later; the job folder itself in window: $( [ $d -le 600 ] && echo yes || echo no )"
    else say "  modified-time window: unknown"; fi
    [ "$ndl" -gt 0 ] && say "  note: $ndl CloudSync-only file(s) were NOT read, so the text answers above may be incomplete"
  done
  # does anything schedule or call them?
  say "who schedules or calls them (counts; names only matched, nothing printed):"
  say "  checking crontab, launchd, running processes and settings..."
  ct=$(crontab -l 2>&1); cn=$(printf '%s\n' "$ct" | grep -a -c -E -e "$JOBRE"); case "$cn" in ''|*[!0-9]*) cn=0;; esac
  say "  crontab lines naming either job: $cn"
  la=0; for dd in "$HOME/Library/LaunchAgents" /Library/LaunchAgents /Library/LaunchDaemons; do
    if [ -d "$dd" ]; then x=$(grep -a -l -s -E -e "$JOBRE" "$dd"/*.plist | wc -l | tr -d ' '); la=$((la+x)); fi
  done
  say "  LaunchAgents/LaunchDaemons plist files naming either job: $la"
  lc=$(launchctl list 2>&1 | grep -a -c -E -e "$JOBRE"); say "  launchctl list lines naming either job: ${lc:-0}"
  pc=$(ps -ax -o command= 2>&1 | grep -a -c -E -e '[s]idevault-backup|[a]rchive-to-sidevault'); say "  running processes whose command names either job: ${pc:-0}"   # bracket trick: the grep does not match itself
  for sf in "$PARENT/settings.json" "$PARENT/settings.local.json"; do
    if [ -f "$sf" ]; then x=$(grep -a -c -E -e "$JOBRE" "$sf"); say "  $(basename "$sf") (user level) lines naming either job: ${x:-0}"; else say "  $(basename "$sf") (user level) found: no"; fi
  done
  say "  hook scripts naming either job (from Section A): $T_MJ"
  other=0; oskip=0; K=0; LASTT=$SECONDS
  say "  listing other files in the Scripts folder (can take a while)..."
  set -f; IFS="$NL"; olist=$(find "$SD" -type f 2>/dev/null); FRC=$?; set +f; IFS="$OLDIFS"
  if [ "$FRC" -ne 0 ]; then say "  WARNING: the listing of the Scripts folder was refused or incomplete (find exit status $FRC). The count below may be too low."; fi
  say "  checking them one by one; a progress line prints about every 2 seconds..."
  set -f; IFS="$NL"
  for f in $olist; do
    IFS="$OLDIFS"
    K=$((K+1)); if [ $((SECONDS-LASTT)) -ge 2 ]; then LASTT=$SECONDS; say "    ...still working: $K other files checked"; fi
    case "$f" in "$SD/sidevault-backup"/*|"$SD/archive-to-sidevault"/*|"$SD/sidevault-backup"|"$SD/archive-to-sidevault") IFS="$NL"; continue;; esac
    fl=$(flags_of "$f"); case "$fl" in *dataless*) oskip=$((oskip+1)); IFS="$NL"; continue;; esac
    if [ ! -r "$f" ]; then oskip=$((oskip+1)); IFS="$NL"; continue; fi
    sz=$(wc -c < "$f" | tr -d ' '); if [ "$sz" -gt 2000000 ]; then oskip=$((oskip+1)); IFS="$NL"; continue; fi
    x=$(grep -a -c -E -e "$JOBRE" "$f"); [ "${x:-0}" -gt 0 ] && other=$((other+1))
    IFS="$NL"
  done
  IFS="$OLDIFS"; set +f
  say "  other files in the Scripts folder naming either job: $other (skipped: CloudSync-only, unreadable or large: $oskip)"
fi

say "SUMMARY (inferred from script text only):"
say "  entries in hooks folder: $TOTAL; scanned: $SCANNED; skipped: $SKIPPED (folders, links out, binary, large)"
say "  hooks whose text writes files: $T_WRITE; of those, write line names a vault/notes word: $T_VAULTW"
say "  hooks whose text reads vault/note paths on a matching line: $T_VAULTR"
say "  hooks with strong network words: $T_NET; start a background process: $T_BG"
say "  hooks not mentioned in settings.json: $T_UNREG; hooks naming the two old jobs: $T_MJ"
say "Reminder: yes/no come from text patterns, not from running anything. Nothing was printed from inside any file."
say "=== Done. Nothing was changed, run, or saved. ==="
