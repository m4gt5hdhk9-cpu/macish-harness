#!/bin/bash
# probe-zip-entries-v1.sh : why can a ditto zip hold MORE file entries than find counts? FAKE DATA ONLY.
# Builds small fake folders, each adding one candidate (extended attributes, symlinks, hard links, dot-folders,
# odd names, an existing ._ file), runs the backup script v8 on each with a practice label, and prints the counts
# plus the fake entry names. Then tries three ditto variants on the xattr folder and an extract round trip.
[ "$(uname)" = Darwin ] || { echo "STOPPED: Mac only"; exit 2; }
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "STOPPED: GitHub runner only (it deletes folders it made)"; exit 2; }
export LC_ALL=C PATH=/usr/bin:/bin:/usr/sbin:/sbin
HERE=$(cd "$(dirname "$0")" && pwd); SCRIPT="$HERE/../scripts/make-mainvault-backup-v8.sh"
W=$(cd "$(mktemp -d /tmp/pz.XXXXXX)" && pwd -P)
[ -n "$W" ] && { case "$W" in /tmp/pz.*|/private/tmp/pz.*) ;; *) false;; esac; } || { echo STOPPED; exit 2; }
sw_vers 2>/dev/null | tr '\n' ' '; echo; /bin/bash --version | head -1

base() {  # base FOLDER : five plain notes in two subfolders
  mkdir -p "$1/notes/a" "$1/notes/b"
  for i in 1 2 3; do printf 'note %s\n' $i > "$1/notes/a/n$i.md"; done
  for i in 4 5; do printf 'note %s\n' $i > "$1/notes/b/n$i.md"; done
}
mk() {  # mk NAME : build case folder W/src-NAME/Vault
  V="$W/src-$1/Vault"; mkdir -p "$V"; base "$V"
  case "$1" in
    plain) ;;
    xattr1) xattr -w com.example.tag yes "$V/notes/a/n1.md" ;;
    xattr3) for f in n1 n2 n3; do xattr -w com.example.tag yes "$V/notes/a/$f.md"; done ;;
    quarantine) xattr -w com.apple.quarantine "0081;00000000;Probe;" "$V/notes/a/n1.md"
                xattr -w com.apple.lastuseddate#PS "12345678abcdefgh" "$V/notes/a/n2.md" ;;
    dirxattr) xattr -w com.example.tag yes "$V/notes/a" ;;
    finderinfo) xattr -wx com.apple.FinderInfo "0000000000000000000C000000000000 00000000000000000000000000000000" "$V/notes/a/n1.md" ;;
    rsrc) xattr -w com.apple.ResourceFork "fork" "$V/notes/a/n1.md" ;;
    flags) chflags hidden "$V/notes/a/n1.md" ;;
    acl) chmod +a "everyone deny delete" "$V/notes/a/n1.md" ;;
    symfile) ln -s notes/a/n1.md "$V/link-to-file" ;;
    symdir) ln -s notes/a "$V/link-to-dir" ;;
    symout) mkdir -p "$W/outside-$1"; for i in 1 2 3 4; do echo x > "$W/outside-$1/o$i.md"; done; ln -s "$W/outside-$1" "$V/link-outside" ;;
    hardlink) ln "$V/notes/a/n1.md" "$V/notes/b/hard.md" ;;
    dotdirs) mkdir -p "$V/.notesapp/plugins" "$V/.git/objects/ab" "$V/.trash"
             echo '{}' > "$V/.notesapp/app.json"; echo x > "$V/.git/objects/ab/cdef"; echo ref > "$V/.git/HEAD"
             echo old > "$V/.trash/gone.md"; printf 'ds' > "$V/.DS_Store"; echo h > "$V/notes/.hidden.md" ;;
    oddnames) printf 'x\n' > "$V/notes/a/caf$(printf '\303\251').md"; printf 'x\n' > "$V/notes/a/sp ace.md"
              printf 'x\n' > "$V/notes/a/emoji$(printf '\360\237\215\216').md" ;;
    dotunderscore) printf 'x\n' > "$V/notes/a/._n1.md" ;;
    empty) : > "$V/notes/a/zero.md"; xattr -w com.example.tag yes "$V/notes/a/zero.md" ;;
  esac
}
CASES="plain xattr1 xattr3 quarantine dirxattr finderinfo rsrc flags acl symfile symdir symout hardlink dotdirs oddnames dotunderscore empty"
for c in $CASES; do
  echo "##CASE $c"
  mk "$c"; V="$W/src-$c/Vault"; D="$W/dst-$c"; mkdir -p "$D"
  echo "find -type f: $(find "$V" -type f | wc -l | tr -d ' ')  find -type l: $(find "$V" -type l | wc -l | tr -d ' ')  files with any xattr: $(find "$V" -type f -exec sh -c 'test -n "$(xattr "$1")"' _ {} \; -print | wc -l | tr -d ' ')"
  /bin/bash "$SCRIPT" "$V" "$D" practice-probe | grep -E '^(Files|Counts|Count cross|Bytes|Sizes|Empty|RESULT|Zip)'
  Z=$(ls "$D"/*.zip 2>/dev/null | head -1)
  if [ -n "$Z" ]; then
    echo "zip entries (non-folder):"; unzip -Z "$Z" | awk '/^[-l]/ {print "  " $1, $4, $NF}' | sed 's/^  /  /'
  fi
  echo CASE-COMPLETE
done

echo "##CASE ditto-variants"
V="$W/src-xattr3/Vault"
for v in default sequester norsrc; do
  O="$W/var-$v.zip"
  case $v in
    default) ditto -c -k --keepParent "$V" "$O" ;;
    sequester) ditto -c -k --sequesterRsrc --keepParent "$V" "$O" ;;
    norsrc) ditto -c -k --norsrc --noextattr --noacl --keepParent "$V" "$O" ;;
  esac
  echo "$v: exit $?  file entries $(unzip -Z1 "$O" | grep -v '/$' | wc -l | tr -d ' ')  ._ entries $(unzip -Z1 "$O" | grep -c '/\._')  __MACOSX entries $(unzip -Z1 "$O" | grep -c '^__MACOSX/')"
done
echo "round trip of default zip with ditto -x -k:"
mkdir -p "$W/rt1"; ditto -x -k "$W/var-default.zip" "$W/rt1"
echo "  files after extract: $(find "$W/rt1" -type f | wc -l | tr -d ' ')  ._ files left: $(find "$W/rt1" -name '._*' | wc -l | tr -d ' ')  xattr back on n1: $(xattr -p com.example.tag "$W/rt1/Vault/notes/a/n1.md" 2>&1)"
echo "round trip of default zip with unzip (no Mac merge):"
mkdir -p "$W/rt2"; (cd "$W/rt2" && unzip -q "$W/var-default.zip")
echo "  files after extract: $(find "$W/rt2" -type f | wc -l | tr -d ' ')  ._ files left: $(find "$W/rt2" -name '._*' | wc -l | tr -d ' ')"
echo "  note bytes identical to source: $(diff -rq -x '._*' "$V" "$W/rt2/Vault" >/dev/null && echo yes || echo NO)"
echo "round trip of default zip with ditto -x -k, note bytes identical: $(diff -rq "$V" "$W/rt1/Vault" >/dev/null && echo yes || echo NO)"
echo "round trip of sequester zip with ditto -x -k:"
mkdir -p "$W/rt3"; ditto -x -k "$W/var-sequester.zip" "$W/rt3"
echo "  files after extract: $(find "$W/rt3" -type f | wc -l | tr -d ' ')  __MACOSX left: $(find "$W/rt3" -name '__MACOSX' | wc -l | tr -d ' ')  xattr back on n1: $(xattr -p com.example.tag "$W/rt3/Vault/notes/a/n1.md" 2>&1)"
echo "find -xattr supported: $(find "$V" -type f -xattr 2>/dev/null | wc -l | tr -d ' ') files with xattr"
echo CASE-COMPLETE
rm -rf "$W"
