# lib.sh: helpers sourced by every case. Runs INSIDE the Mac-like harness. FAKE DATA ONLY.
# Needs: W (a fresh work folder), SD (folder holding the script under test).
# Everything printed goes through norm(), which removes what legitimately differs between two runs (the work folder name,
# clock times, process ids, timing lines). Names of the fake data are built from neutral words, so both vocabularies see the same data.
set +e
export LC_ALL=C
norm() {
  sed -e "s#$W#<W>#g" \
      -e 's/[0-9]\{4\}-[0-9][0-9]-[0-9][0-9]-[0-9]\{4\}/<STAMP>/g' \
      -e 's/[0-9]\{4\}-[0-9][0-9]-[0-9][0-9][ T][0-9][0-9]:[0-9][0-9]\(:[0-9][0-9]\)\{0,1\}/<DT>/g' \
      -e 's/[0-9]\{4\}-[0-9][0-9]-[0-9][0-9]/<DATE>/g' \
      -e 's/[0-9][0-9]*:[0-9][0-9]:[0-9][0-9]/<TIME>/g' \
      -e 's/[0-9]\{10\}/<EPOCH>/g' -e '/still working/d' -e '/^Elapsed/d'
}
mkshims() {  # a ditto stand-in (the Linux harness has no ditto; a real Mac has one and keeps it) and a fake "is the app running" process
  mkdir -p "$W/sh"
  if [ ! -x /usr/bin/ditto ]; then cat > "$W/sh/ditto" <<'SH'
#!/bin/bash
# stand-in for ditto: "ditto -c -k --keepParent SRC OUT" makes a zip; "ditto SRC DST" copies the contents of SRC into DST
case " $* " in
  *" -c "*)
    for a in "$@"; do OUT="$a"; done
    n=$#; i=0; for a in "$@"; do i=$((i+1)); [ $i -eq $((n-1)) ] && SRC="$a"; done
    P=$(dirname "$SRC"); B=$(basename "$SRC"); rm -f "$OUT"; ( cd "$P" && zip -qr "$OUT" "$B" ); exit $?;;
  *) n=$#; i=0; for a in "$@"; do i=$((i+1)); [ $i -eq $((n-1)) ] && SRC="$a"; [ $i -eq $n ] && DST="$a"; done
     mkdir -p "$DST" && cp -R "$SRC"/. "$DST"/; exit $?;;
esac
SH
  chmod +x "$W/sh/ditto"; fi
  cp "${MACISH_GNU:-/bin}/sleep" "$W/sh/Notesapp" 2>/dev/null
}
fakevault() {  # fakevault DIR : a small fake vault (a folder holding an app settings folder, some notes, one empty note)
  mkdir -p "$1/.notesapp" 
  local i; for i in 1 2 3; do mkdir -p "$1/Folder $i"; printf 'fake note %s\n' "$i" > "$1/Folder $i/note.md"; done
  : > "$1/empty.md"
}
tree() {  # tree DIR : names, kinds and sizes of plain-text files only (zip bytes differ with the clock, so zips show size class only)
  ( cd "$1" && find . -print | sort | while IFS= read -r p; do
      if [ -d "$p" ]; then echo "d $p"; elif [ -L "$p" ]; then echo "l $p"; else
        case "$p" in *.zip|*.partial) echo "f $p (zip)";; *) echo "f $p lines=$(wc -l < "$p" | tr -d ' ')";; esac; fi; done ) | norm
}
show() {  # show NAME RC FILE : prints one labelled, normalised result
  echo "=== $1 | exit=$2"; norm < "$3"
}
