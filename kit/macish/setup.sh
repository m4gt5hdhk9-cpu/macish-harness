#!/bin/bash
# setup.sh : builds the Mac-faithful Linux harness ("macish") under $MACISH_HOME (default /opt/macish).
# SANDBOX ONLY (cloud Linux, root, Ubuntu 24.04). FAKE DATA ONLY. Never run on a Mac.
# Steps: apt packages -> pinned bash 3.2.57 (get-bash32-v2.sh, sha256 checked) -> Apple-source BSD tools
# (build/build-apple-tools.sh) -> assemble a /usr/bin look-alike -> self-check.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
M=${MACISH_HOME:-/opt/macish}
[ "$(id -u)" = 0 ] || { echo "STOPPED: run as root in the sandbox"; exit 1; }
# realbin TOOL: path of a real program (ELF binary) for TOOL. A wrapper script earlier on PATH (some sandboxes put one in front
# of rm) is skipped, because copying it made every rm in the harness hang. Scripts are accepted only for the tools that are
# scripts on every Linux (gunzip zcat shasum zgrep).
realbin() { local t=$1 p; for p in $(type -aP "$t" 2>/dev/null) /usr/bin/$t /bin/$t /usr/local/bin/$t; do
    [ -f "$p" ] || continue
    if [ "$(head -c4 "$p" 2>/dev/null | od -An -c | tr -d ' ')" = '177ELF' ]; then echo "$p"; return; fi
    case $t in gunzip|zcat|shasum|zgrep) echo "$p"; return;; esac
  done; return 0; }
echo "== 1. packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -y -qq -o Dpkg::Options::=--force-confold zsh ciopfs fuse3 libbsd-dev libmd-dev zlib1g-dev liblzma-dev libbz2-dev \
  bison git curl python3 zip unzip libarchive-tools perl locales gcc make util-linux curl rsync file xxd sqlite3 procps bsdextrautils >/dev/null
locale-gen en_US.UTF-8 >/dev/null 2>&1 || true
echo "== 2. pinned bash 3.2.57"
H=$(sha256sum "$HERE/pinned/get-bash32-v2.sh" | cut -d' ' -f1)
[ "$H" = f38c9c2d944cc02a0d7a85f31593f90920f3e5fcac5c11f5d34c31f7aeb8924f ] || { echo "STOPPED: get-bash32-v2.sh hash changed"; exit 1; }
if [ ! -x /tmp/b32/root/usr/local/bin/bash ]; then rm -rf /tmp/b32; bash "$HERE/pinned/get-bash32-v2.sh" >/tmp/get-bash32.log 2>&1 || { tail -5 /tmp/get-bash32.log; exit 1; }; fi
echo "   $(/tmp/b32/root/lib/ld-musl-x86_64.so.1 --library-path /tmp/b32/root/usr/lib:/tmp/b32/root/lib /tmp/b32/root/usr/local/bin/bash --version | head -1)"
mkdir -p "$M"; rm -rf "$M/b32"; mkdir -p "$M/b32"; cp -a /tmp/b32/root "$M/b32/root"; chmod -R a+rX "$M/b32"
echo "== 3. Apple BSD tools"
bash "$HERE/build/build-apple-tools.sh" "$M/apple" 2>&1 | grep -E "^(source|BUILT|FAILED)" | tee "$M.build.log" || true
echo "== 4. assemble $M/root/usr/bin (what a script sees as /usr/bin and /bin)"
R=$M/root/usr/bin; G=$M/gnu
rm -rf "$M/root" "$G"; mkdir -p "$R" "$G" "$M/Users/tester" "$M/etc"
cp "$M"/apple/bin/* "$R"/
gcc -O1 -o "$R/bash" "$HERE/bashwrap.c"; gcc -O1 -DAS_SH -o "$R/sh" "$HERE/bashwrap.c"
cp "$(realbin zsh)" "$R/zsh"
cp "$HERE"/shims/* "$R"/
chmod 755 "$R"/*                        # shims may arrive without the executable bit
# programs run-macish.sh needs after /usr/bin is hidden (it calls them from $M/sys)
mkdir -p "$M/sys"; for t in setpriv env unshare; do cp "$(realbin $t)" "$M/sys/$t"; done; chmod 755 "$M/sys"/*
cp "$HERE"/etc/passwd "$HERE"/etc/group "$HERE"/etc/bashenv "$M/etc/"
# --- GNU-backed commands that macOS also has. They run the Linux program, behind a guard that checks the options
# against the real getopt string in Apple's own source (tags in build/build-apple-tools.sh). So "-b", "-B", "-T",
# "--max-depth" and the like fail the way they do on a Mac. The guard checks option LETTERS only: what an option
# MEANS can still differ from macOS. [Inferred: option strings read from Apple source, behaviour not compared on a Mac]
guard() { # tool getopt-string
  t=$1; o=$2; p=$(realbin $t || true); [ -n "$p" ] || { echo "   (no host $t to wrap)"; return; }
  cp "$p" "$G/$t"
  [ -e "$R/$t" ] && return
  cat > "$R/$t" <<EOG
#!/bin/bash
# macish guard for $t: option letters from Apple's source. Linux $t runs underneath.
OPTIND=1
while getopts ":$o" _o; do case \$_o in
  \?) echo "$t: illegal option -- \$OPTARG [macish guard: not an option of the macOS $t]" >&2; exit 64;;
  :) echo "$t: option requires an argument -- \$OPTARG [macish guard]" >&2; exit 64;; esac; done
for a in "\$@"; do case "\$a" in --) break;; --si) ;; --[a-z]*) echo "$t: illegal option -- \$a [macish guard: GNU long option]" >&2; exit 64;; esac; done
EOG
  [ "$t" = ps ] && cat >> "$R/$t" <<'EOG'
case " $* " in *etimes*|*euser*|*" cmd"*|*,cmd*|*=cmd*|*nlwp*|*" lwp"*) echo "ps: unknown keyword [macish guard: GNU-only ps keyword]" >&2; exit 64;; esac
EOG
  echo "exec \"$G/$t\" \"\$@\"" >> "$R/$t"; chmod +x "$R/$t"
}
guard cp   'HLPRacfilNnprSsvXx'
guard mv   'fhinv'
guard rm   'dfiIPRrvWx'
guard du   'AB:HI:LPasd:cghklmnrt:x'
guard df   'abcgHhIiklmnPt:T:Y,'
guard chmod 'HLPRXfghorstuvwx'
guard chown 'HLPRfhnvx'
guard chgrp 'HLPRfhnvx'
guard ps   'aACcdeEfg:G:hjLlMmO:o:p:rSTt:U:u:vwx'
guard tr   'Ccdsu'
guard install 'B:bCcD:df:g:h:l:M:m:N:o:pSsT:Uv'
guard pgrep 'DF:G:ILP:U:ac:d:fg:ilnoqt:u:vx'
guard pkill 'DF:G:ILP:U:ac:d:fg:ilnoqt:u:vx'
guard readlink 'fn'
guard sleep ''
for t in dirname basename id expr env true false mkfifo dd cmp diff gzip gunzip zcat od sync nohup whoami hostname pwd kill cksum; do
  p=$(realbin $t || true); [ -n "$p" ] || continue; cp "$p" "$G/$t"; [ -e "$R/$t" ] && continue
  printf '#!/bin/bash\nfor a in "$@"; do case "$a" in --) break;; --[a-z]*) echo "%s: illegal option -- $a [macish guard: GNU long option; short options NOT checked]" >&2; exit 64;; esac; done\nexec "%s/%s" "$@"\n' "$t" "$G" "$t" > "$R/$t"; chmod +x "$R/$t"
done
# present on a Mac, run as the Linux program with NO option check: curl rsync file xxd iconv getconf sqlite3 hexdump
for t in curl rsync file xxd iconv getconf sqlite3 hexdump; do p=$(realbin $t || true); [ -n "$p" ] && cp "$p" "$R/$t"; done
# present on a Mac but not simulated: they fail loudly with exit 70 instead of "command not found"
for t in open pbcopy pbpaste defaults mdls osascript lsof xattr diskutil mdfind say caffeinate codesign spctl tmutil; do
  printf '#!/bin/bash\necho "macish: %s exists on a Mac but is not simulated here (exit 70). Test it on a real Mac." >&2\nexit 70\n' "$t" > "$R/$t"; chmod +x "$R/$t"; done
cp "$(realbin md5sum)" "$G/md5sum"
cp "$(realbin bsdtar)" "$G/bsdtar"; ln -sf "$G/bsdtar" "$R/tar" 2>/dev/null || cp "$G/bsdtar" "$R/tar"
for t in unzip zip perl env; do cp "$(realbin $t)" "$R/$t"; done
cp "$(realbin shasum)" "$R/shasum" 2>/dev/null || true
ln -sf bash "$R/-bash" 2>/dev/null || true
chmod -R a+rX "$M"
echo "== 5. self-check"
"$HERE/run-macish.sh" -- /bin/bash -c 'echo "bash: $BASH_VERSION  OSTYPE=$OSTYPE"; find --version 2>&1 | head -1; ls -lO / | head -2; zsh --version'
echo "== 6. rm and other file commands must really run (a hang here means a wrapper was copied)"
for t in rm cp mv chmod; do
  head -c4 "$G/$t" 2>/dev/null | od -An -c | tr -d ' ' | grep -q '177ELF' || { echo "STOPPED: $G/$t is not a real binary"; exit 1; }
done
timeout 20 "$HERE/run-macish.sh" -- /bin/bash -c 'cd /Users/tester && touch sc.$$ && cp sc.$$ sc2.$$ && mv sc2.$$ sc3.$$ && rm -f sc.$$ sc3.$$ && echo "self-check: touch cp mv rm ok"' || { echo "STOPPED: rm/cp/mv self-check failed or hung"; exit 1; }
timeout 20 "$HERE/run-macish.sh" -- /bin/bash -c 'cd /Users/tester && x=$(echo a b | awk "{printf \"%s-%d-%5.2f\", \$1, NF, 1.5}") && [ "$x" = "a-2- 1.50" ] && mkdir -p sc.d.$$ && cd sc.d.$$ && echo q > f && zip -q z.zip f && unzip -l z.zip >/dev/null && cksum f >/dev/null && cd .. && rm -rf sc.d.$$ && echo "self-check: awk printf, zip, unzip, cksum ok"' || { echo "STOPPED: awk printf / zip / unzip / cksum self-check failed"; exit 1; }
echo "SETUP DONE: $M"
