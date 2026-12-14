#!/bin/bash
# replay.sh : replays the Mac-only failures we know of, once on plain Linux ("host": bash 5 + GNU tools) and once in the
# macish harness. SIG is the text that identifies the Mac behaviour. CAUGHT = macish shows SIG and plain Linux does not.
# SANDBOX ONLY, FAKE DATA ONLY. Prints a markdown table to $OUT/replay-table.md.
HERE=$(cd "$(dirname "$0")" && pwd); RUN=$HERE/../run-macish.sh; M=${MACISH_HOME:-/opt/macish}
OUT=${1:-/tmp/replay-out}; rm -rf "$OUT"; mkdir -p "$OUT"; : > "$OUT/table.md"; caught=0; same=0; total=0; miss=0
row() { # id | what happened | source | script | SIG regex | extra run-macish options
  id=$1; what=$2; src=$3; script=$4; sig=$5; opt=${6:-}
  total=$((total+1))
  timeout -s KILL 25 "$RUN" $opt -- /bin/bash -c "$script" >"$OUT/$id.mac" 2>&1; echo "exit=$?" >> "$OUT/$id.mac"
  timeout -s KILL 25 bash -c "$script" >"$OUT/$id.host" 2>&1; echo "exit=$?" >> "$OUT/$id.host"
  grep -Eq -- "$sig" "$OUT/$id.mac" && m=yes || m=no
  grep -Eq -- "$sig" "$OUT/$id.host" && h=yes || h=no
  if [ $m = yes ] && [ $h = no ]; then v="CAUGHT"; caught=$((caught+1))
  elif [ $m = yes ]; then v="shown (Linux shows it too)"; same=$((same+1))
  else v="NOT CAUGHT"; miss=$((miss+1)); fi
  printf '| %s | %s | %s | %s |\n' "$id" "$what" "$src" "$v" >> "$OUT/table.md"
}
# dataless stand-in (set on the host side: the harness keeps BSD flags in the user.macish.flags attribute)
mkdir -p "$M/ci-backing/dl"; echo x > "$M/ci-backing/dl/a"
python3 -c "import os;os.setxattr('$M/ci-backing/dl/a','user.macish.flags',b'0x40000020')"; chown -R 501:20 "$M/ci-backing/dl"
LOOP='f(){ i=0; while [ $i -lt 700 ]; do while read -r x; do :; done < <(echo a); i=$((i+1)); done; }'
row R01 "bash 3.2 crashes (segfault) after a few hundred process substitutions in one function; a long script stopped silently" "known Mac-only failure, bash 3.2 notes" "$LOOP; f; echo finished" '^exit=139$'
row R02 "an EXIT trap plus that crash loops forever on bash 3.2; a script printed nothing and never finished" "known Mac-only failure, bash 3.2 notes" "trap 'echo bye' EXIT; $LOOP; f; echo finished" '^exit=137$'
row R03 "a case pattern inside \$( ) is a syntax error on bash 3.2" "known Mac-only failure, bash 3.2 notes" 'x=$(case a in a) echo y;; esac); echo "x=$x"' 'syntax error near unexpected token'
row R05 "Apple awk stops with \"towc: multibyte conversion failure\" when a name is cut mid-character" "real macOS runner log" 'printf "caf\303\n" | awk "\$0 ~ /^[a-z]+\$/ {print 1}"' 'towc: multibyte conversion failure'
row R06 "the same awk line passes with LC_ALL=C (regression guard)" "real macOS runner log" 'printf "caf\303\n" | LC_ALL=C awk "\$0 ~ /^[a-z]+\$/ {print 1}"; echo done' '^done$'
row R07 "awk -v with a newline in the value fails (\\"newline in string\\")" "BSD awk behavior" 'w="$(printf "a\nb")"; awk -v x="$w" "BEGIN{print length(x)}"' 'newline in string'
row R08 "sed -i without a suffix argument is an error on macOS" "BSD sed [Doc: sed(1)]" 'cd /tmp; echo a > sedt.$$; sed -i s/a/b/ sedt.$$; rm -f sedt.$$' 'invalid command code|unterminated substitute pattern|extra characters at the end'
row R09 "find needs a path, and -printf does not exist" "BSD find" 'cd /tmp; find -name zz 2>&1; find /tmp -maxdepth 0 -printf "%p\n" 2>&1' 'unknown primary or operator'
row R10 "grep -P does not exist" "BSD grep; runner log shows \\"BSD grep 2.6.0-FreeBSD\\"" 'echo hi | grep -P h 2>&1 | head -1' '^usage: grep'
row R11 "grep -r with no path prints ./name:line (scripts that compare names break)" "BSD grep (Apple source)" 'cd /tmp && mkdir -p grr && echo needle > grr/f && cd grr && grep -r needle' '^\./f:needle'
row R12 "head -n -1 is an error" "BSD head" 'printf "1\n2\n" | head -n -1 2>&1' 'illegal line count'
row R13 "date -d does not exist" "BSD date" 'date -d yesterday 2>&1 | head -1' 'invalid option -- .d.'
row R14 "stat -c does not exist (macOS uses -f)" "BSD stat" 'stat -c %s /etc/hosts 2>&1 | head -1' 'invalid option -- .c.'
row R15 "xargs does not run the command when the input is empty" "BSD xargs" 'r=$(printf "" | xargs echo RAN); echo "ran=[$r]"' 'ran=\[\]'
row R16 "wc output is padded with spaces, so a text comparison with \\"2\\" fails" "BSD wc" 'n=$(printf "a\nb\n" | wc -l); [ "$n" = "2" ] && echo equal || echo "not equal: [$n]"' 'not equal: \[ +2\]'
row R17 "GNU-only commands are missing on a Mac: sha256sum, md5sum, tac, timeout" "Mac tool list" 'for c in sha256sum md5sum tac timeout; do command -v $c >/dev/null && echo "has $c" || echo "missing $c"; done' 'missing sha256sum'
row R18 "ls -lO prints a flags column (the dataless check); GNU ls has no -O" "BSD ls" 'ls -lO /etc/hosts 2>&1 | head -1' '^-rw'
row R19 "ls -l0 (zero) typo for -lO gives the BSD usage text" "known typo case, BSD ls" 'ls -l0 /etc/hosts 2>&1 | head -2' '^usage: ls'
row R20 "a cloud-only file (flags compressed,dataless) shows in ls -lO and stat -f %Sf" "BSD ls flags" 'd=/Users/dl; [ -d $d ] || exit 0; cd $d && ls -lO a | head -1; stat -f "%Sf" a' 'compressed,dataless'
row R21 "case-insensitive disk: writing a folder name in other letter case lands in the existing folder, no sibling" "case-insensitive APFS behavior" 'd=/Users/tester/ci.$$; [ -d /Users/tester ] || d=/tmp/hostci.$$; mkdir -p $d; cd $d && mkdir -p out-dir && echo x > OUT-DIR/x.md && echo "dirs=$(ls | tr "\n" " ")"' '^dirs=out-dir $'
row R22 "zsh: a pasted # comment line is not a comment in an interactive shell" "zsh manual (INTERACTIVE_COMMENTS off)" 'printf "echo hi\n# a comment\n" | zsh -f -i 2>&1 | grep -c "command not found"' '^1$'
row R23 "zsh: a glob with no match is an error" "zsh manual (NOMATCH)" 'cd /tmp && printf "ls *.nomatchzz\n" | zsh -f -i 2>&1 | grep -c "no matches found"' '^1$'
row R24 "macOS bash reports OSTYPE=darwin..., so a script that branches on it takes the Mac path" "real macOS runner log" 'echo "ostype=$OSTYPE"; uname -s; sw_vers -productVersion' 'ostype=darwin26'
row R25 "GNU-only du -b is not a macOS option (reviewer found it silently passing)" "BSD option check" 'du -b /etc/hosts 2>&1 | head -1' 'illegal option'
row R26 "df -B1 is not a macOS option" "BSD option check" 'df -B1 / 2>&1 | head -1' 'illegal option'
row R27 "ps -eo etimes is not a macOS keyword" "BSD option check" 'ps -eo etimes 2>&1 | head -1' 'unknown keyword'
row R28 "cp -T is not a macOS option" "BSD option check" 'cp -T /etc/hosts /tmp/x 2>&1 | head -1' 'illegal option'
row R29 "chflags cannot set dataless (macOS: read-only flag)" "chflags(2) man page [Doc]" 'cd /tmp && touch cf.$$ && chflags dataless cf.$$ 2>&1 | head -1' 'not permitted|Operation not permitted'
{ echo "| ID | What happened on a real Mac | Where we know it from | Harness result |"; echo "|---|---|---|---|"; cat "$OUT/table.md"; } > "$OUT/replay-table.md"
echo "TOTAL $total  CAUGHT (Linux alone misses it) $caught  SHOWN BUT ALSO ON LINUX $same  NOT CAUGHT $miss"
