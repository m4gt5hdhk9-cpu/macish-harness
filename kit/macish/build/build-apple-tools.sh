#!/bin/bash
# build-apple-tools.sh OUTDIR
# Builds Apple's OWN open-source BSD command sources (macOS 26.5 release, apple-oss-distributions on GitHub)
# on Linux, so scripts meet the real BSD option parsing and behaviour: find, xargs, stat, sed, grep, awk.
# SANDBOX ONLY. FAKE DATA ONLY. Needs: gcc, bison, libbsd-dev, libmd-dev, zlib1g-dev, liblzma-dev, libbz2-dev, git.
# Pins: tags from distribution-macOS release macos-265 (macOS 26.5). macOS 27 sources were not on GitHub when this was written.
set -eu
OUT=${1:?usage: build-apple-tools.sh OUTDIR}
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$OUT/src; BIN=$OUT/bin; WORK=$OUT/work
mkdir -p "$SRC" "$BIN" "$WORK"
clone() { # repo tag
  [ -d "$SRC/$1" ] || git clone -q --depth 1 --branch "$2" "https://github.com/apple-oss-distributions/$1.git" "$SRC/$1"
  echo "source $1 tag $2 commit $(git -C "$SRC/$1" rev-parse HEAD)"
}
clone shell_cmds shell_cmds-329
clone file_cmds  file_cmds-479
clone text_cmds  text_cmds-199
clone awk        awk-40
# Apple Libc fflagstostr (flag names and order), tag Libc-1752.120.2
[ -f "$SRC/strtofflags.c" ] || curl -fsS -o "$SRC/strtofflags.c" https://raw.githubusercontent.com/apple-oss-distributions/Libc/Libc-1752.120.2/gen/strtofflags.c
CFLAGS="-Wno-all -Wno-extra -Wimplicit-function-declaration -O1 -include $HERE/compat.h -I$HERE/inc"
ok=""; bad=""
build() { # name srcdir [extra libs]   (set APPLEMODE=1 to compile Apple's __APPLE__ code paths)
  n=$1; d=$2; shift 2
  DEFS=""; [ "${APPLEMODE:-0}" = 1 ] && DEFS="-D__APPLE__"
  w=$WORK/$n; rm -rf "$w"; mkdir -p "$w"; cp "$d"/*.[chy] "$w"/ 2>/dev/null || true
  ( cd "$w"
    # BSD getopt stops at the first non-option; glibc's permutes. Make it stop, like macOS.
    [ "$n" = ls ] && sed -i 's/fflagstostr(sp->st_flags)/fflagstostr(macish_flags_fts(cur))/' ls.c
    [ "$n" = chflags ] && sed -i 's/p->fts_statp->st_flags/macish_flags_num(p->fts_accpath)/g' chflags.c
    [ "$n" = stat ] && sed -i 's/st->st_flags/macish_flags_num(file)/g' stat.c
    sed -i 's/getopt\( \?\)(argc, argv, "/getopt\1(argc, argv, "+/' *.c
    for y in *.y; do [ -f "$y" ] && bison -y -o "${y%.y}.c" "$y" 2>/dev/null; done
    for f in *.c; do gcc -c $DEFS $CFLAGS "$f" -o "${f%.c}.o" 2>&1 | sed -n "s/.*implicit declaration of function .\(.*\)..*/IMPLICIT \1/p" | sort -u >> "$WORK/implicit.txt"; [ -f "${f%.c}.o" ] || exit 1; done
    gcc -c -w -include "$HERE/compat.h" "$HERE/stubs.c" -o stubs.o
    gcc -c -w -include "$HERE/compat.h" "$HERE/flags.c" -o flagsx.o
    gcc -c -w -include "$HERE/compat.h" "$SRC/strtofflags.c" -o strtofflags.o
    gcc -o "$BIN/$n" *.o -lbsd -lmd -lm "$@" ) && ok="$ok $n" || bad="$bad $n"
}
build find  "$SRC/shell_cmds/find"
build xargs "$SRC/shell_cmds/xargs"
build stat  "$SRC/file_cmds/stat"
build sed   "$SRC/text_cmds/sed"
build grep  "$SRC/text_cmds/grep" -lz -llzma -lbz2
for t in cut comm paste sort; do build $t "$SRC/text_cmds/$t"; done
# Apple's own __APPLE__ code paths (they avoid FreeBSD-only capsicum and need small stand-in headers)
for t in head tail wc uniq cat column fold nl rev split join; do APPLEMODE=1 build $t "$SRC/text_cmds/$t"; done
APPLEMODE=1 build ls "$SRC/file_cmds/ls"
APPLEMODE=1 build chflags "$SRC/file_cmds/chflags"
for t in touch mkdir ln rmdir; do build $t "$SRC/file_cmds/$t"; done
for t in date mktemp realpath printf seq which tee; do build $t "$SRC/shell_cmds/$t"; done
# awk: own recipe (makefile uses bison and a generated proctab.c)
( w=$WORK/awk; rm -rf "$w"; mkdir -p "$w"; cp "$SRC/awk/src/"* "$w"/ 2>/dev/null; cd "$w"
  sed -i '1i #include <wctype.h>' b.c
  for f in b lex lib main parse run tran awkgram.tab; do gcc -c -w -O1 -D_GNU_SOURCE -include "$HERE/macish_mb.h" -I"$HERE/inc" $f.c -o $f.o || exit 1; done
  gcc -w -D_GNU_SOURCE -o maketab maketab.c -lm && ./maketab awkgram.tab.h > proctab.c
  gcc -c -w -O1 proctab.c -o proctab.o
  cat > stubs_awk.c <<'EOS'
#include <wchar.h>
#include <locale.h>
void __collate_lookup_l(wchar_t *c, int *len, int *prim, int *sec, locale_t l){ *prim = (int)c[0]; *sec = 0; }
const char *fmtcheck(const char *f, const char *d){ return f; }
EOS
  gcc -c -w stubs_awk.c -o stubs_awk.o
  gcc -o "$BIN/awk" b.o lex.o lib.o main.o parse.o run.o tran.o awkgram.tab.o proctab.o stubs_awk.o -lm ) && ok="$ok awk" || bad="$bad awk"
echo "BUILT:$ok"; echo "FAILED:${bad:- none}"
