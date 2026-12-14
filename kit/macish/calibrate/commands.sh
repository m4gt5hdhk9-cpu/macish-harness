#!/bin/bash
# calibrate/commands.sh : prints the output of a fixed list of small commands on whatever machine runs it. Run it on the
# macOS runner (1 minute) and in the harness (run-macish.sh -- /bin/bash calibrate/commands.sh), then diff the two outputs.
# Every difference is a place where the harness is not faithful. FAKE DATA ONLY; run in a fresh folder.
W=$(mktemp -d "${TMPDIR:-/tmp}/cal.XXXXXX"); cd "$W" || exit 1
echo "## versions"; /bin/bash --version | head -1; sed --version 2>&1 | head -1; grep --version | head -1; awk --version 2>&1 | head -1; zsh --version
echo "## OSTYPE=$OSTYPE MACHTYPE=$MACHTYPE"; uname -s; uname -m; sw_vers
mkdir -p d/Sub; printf 'x\n' > d/a.md; printf 'y\n' > "d/Caf$(printf '\303\251').md"; : > d/empty; ln -s a.md d/link
echo "## ls -l (names, no dates)"; ls -lO d | sed 's/[A-Z][a-z][a-z] [ 0-9][0-9] [ 0-9:]*[0-9]/DATE/' | sed 's/'"$(id -un)"'/USER/'
echo "## ls -l@ and -d"; ls -ld@ d | sed 's/[A-Z][a-z][a-z] [ 0-9][0-9] [ 0-9:]*[0-9]/DATE/' | sed 's/'"$(id -un)"'/USER/'
echo "## stat"; stat -f '%Sp %l %z %f %Sf' d/a.md d/link; stat -L -f '%Sp' d/link; stat -f '%N %Y' d/link
echo "## wc"; printf 'a b\nc\n' | wc; printf 'a\n' | wc -l; wc -c d/a.md
echo "## find"; find d | sort; find d -type f -newermt 2000-01-01 | sort; find d -name '*.MD' ; find d -iname '*.MD' | sort; find d -empty
echo "## grep"; grep -r x d | sort; grep -rI y d | sort; grep -c . d/a.md; echo ab | grep -o 'a\+' ; echo 'a+b' | grep -E 'a\+'
echo "## sed"; echo 'a+b' | sed 's/a\+/X/'; echo 'aab' | sed -E 's/a+/X/'; echo hello | sed 's/\(h\)/[\1]/'; printf 'one\n' | sed 's/o/\
/'; echo 'foo bar' | sed 's/\<bar/X/'; echo 'foo bar' | sed 's/\bbar/X/'
echo "## awk"; echo 'caf'$(printf '\303\251')' x' | awk '{print length($1)}'; echo 'caf'$(printf '\303\251') | awk '{print toupper($0)}'; printf 'a\n' | LC_ALL=C awk '{print length($0)}'
echo "## xargs/head/tail/sort/date"; printf '' | xargs echo RAN; printf '1\n2\n3\n' | tail -n 2; printf '1\n2\n' | head -n 1; printf 'b\na\n' | sort; date -r 0 -u +%Y-%m-%d; date -j -f '%Y-%m-%d %H:%M:%S' '2020-01-02 03:04:05' +%s 2>&1
echo "## missing commands"; for c in sha256sum md5sum tac timeout readlink realpath shasum md5 seq stdbuf gsed ditto plutil launchctl; do command -v $c >/dev/null && echo "has $c" || echo "missing $c"; done
echo "## case-insensitive folder?"; mkdir -p cs; : > cs/Aa; [ -e cs/aA ] && echo "case-insensitive" || echo "case-sensitive"
echo "## bash 3.2 traps"; f(){ i=0; while [ $i -lt 700 ]; do while read -r x; do :; done < <(echo a); i=$((i+1)); done; }; ( f; echo "700 ok" ) 2>&1; echo "exit $?"
echo "## zsh interactive"; printf 'echo one
# c
ls *.nomatchzz
exit
' > zin.txt; zsh -f -i < zin.txt > zout.txt 2>&1; sed 's/^[^ ]* % //' zout.txt | head -5
cd /; rm -rf "$W"
