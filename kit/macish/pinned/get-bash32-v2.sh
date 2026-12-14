#!/bin/bash
# get-bash32-v2.sh : get bash 3.2.57 (the version macOS ships) for the test harness, from the official
# Docker Hub image library/bash:3.2 (linux/amd64), PINNED by digest, and verify every download before use.
#
# SANDBOX ONLY. Never run this on a real Mac. It does not touch anything outside /tmp/b32 and ~/b32work.
#
# What changed from v1 (get-bash32.sh):
#   - v1 took whatever "bash:3.2" pointed to that day and never checked a hash; tar errors were hidden (|| true).
#   - v2 pins the exact amd64 image manifest and every layer by sha256 (the ones used for all test runs),
#     fetches the manifest BY DIGEST (not by tag), checks the manifest's own sha256 and that its layer list is
#     exactly the pinned list, downloads each layer, checks its sha256 and size, and stops on any mismatch.
#   - Extraction is done by a small Python checker, entry by entry: it refuses absolute paths, ".." paths,
#     hard links pointing outside the tree, device/fifo entries and OCI whiteouts, and it refuses to write
#     through any symlinked or non-folder parent, so nothing can land outside /tmp/b32/root. An existing link
#     at the final spot is removed and replaced, never followed. setuid/setgid bits are dropped. Symlinks
#     inside the image (some point to absolute paths such as /etc/ssl/certs) are created as links only and
#     never followed. Any refusal or error stops the script.
#     (Python's built-in "tar"/"data" filters were tried first and wrongly refused this image: they follow an
#     existing absolute symlink at the final spot on the HOST when checking, e.g. bin/base64 -> /bin/busybox.)
#   - It prints every hash it checked.
#
# Pins (recorded 2026-12-12 from the registry; image annotations: version 3.2.57, base alpine:3.25,
# created 2026-12-08T22:05:41Z, source github.com/tianon/docker-bash @ 74e95c3c):
#   amd64 manifest  sha256:c23252a99b7e8b9d2bac92e79fde3baaf4eb06cf93427a11f3d95acbf4ff2525
#   layer 1         sha256:916b0eb93fdee80c2fba4dbe91e5d1bec47c7d8424a3a15ad7f7526b3032a30b  3870084 bytes
#   layer 2         sha256:f260509879ac237430bf85291845991d823e31da465a6b4c1e3d04977e903933  1638297 bytes
#   layer 3         sha256:0992f4260c296192ec58cb8b45708da8a27d4c2619f19864a420affbeb0690a6  335 bytes
# If Docker Hub ever stops serving these exact digests, this script stops; it never falls back to the tag.
#
# Needs: curl, python3 (3.12+ for tarfile filters), sha256sum. Hosts: auth.docker.io, registry-1.docker.io
# and the registry's blob CDN. Running the downloaded bash may need the person's approval (auto mode asks).
set -euo pipefail

MANIFEST='sha256:c23252a99b7e8b9d2bac92e79fde3baaf4eb06cf93427a11f3d95acbf4ff2525'
LAYERS='sha256:916b0eb93fdee80c2fba4dbe91e5d1bec47c7d8424a3a15ad7f7526b3032a30b 3870084
sha256:f260509879ac237430bf85291845991d823e31da465a6b4c1e3d04977e903933 1638297
sha256:0992f4260c296192ec58cb8b45708da8a27d4c2619f19864a420affbeb0690a6 335'

BASE=/tmp/b32
ROOT=$BASE/root
DL=$BASE/dl-v2
REG=https://registry-1.docker.io/v2/library/bash

fail() { echo "STOPPED: $*" >&2; echo "Nothing was extracted after this point. Remove $DL and $ROOT before trying again." >&2; exit 1; }

if [ -e "$ROOT" ] && [ -n "$(ls -A "$ROOT" 2>/dev/null)" ]; then
  fail "$ROOT already has files. Remove it first (rm -rf $ROOT) so nothing old mixes with the verified copy."
fi
rm -rf "$DL"; mkdir -p "$DL" "$ROOT"

TOK=$(curl -fsS "https://auth.docker.io/token?service=registry.docker.io&scope=repository:library/bash:pull" \
      | python3 -I -c 'import sys,json;print(json.load(sys.stdin)["token"])') || fail "could not get a registry token"

# 1. Manifest, fetched by its pinned digest, then hashed locally.
curl -fsS -H "Authorization: Bearer $TOK" \
     -H 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
     -o "$DL/manifest.json" "$REG/manifests/$MANIFEST" || fail "could not download the pinned manifest"
GOT="sha256:$(sha256sum "$DL/manifest.json" | cut -d' ' -f1)"
echo "manifest  expected $MANIFEST"
echo "manifest  got      $GOT"
[ "$GOT" = "$MANIFEST" ] || fail "manifest hash mismatch"

# 2. The manifest's layer list must be exactly the pinned list (digest and size, same order).
LIST=$(python3 -I -c 'import sys,json
m=json.load(open(sys.argv[1]))
for l in m["layers"]:
    assert l["mediaType"].endswith("tar+gzip"), l["mediaType"]
    print(l["digest"], l["size"])' "$DL/manifest.json") || fail "could not read the manifest's layer list"
[ "$LIST" = "$LAYERS" ] || fail "the manifest's layer list differs from the pinned list"
echo "layer list matches the pinned list (3 layers)"

# 3. Download every layer and verify it BEFORE extracting any of them.
n=0
while read -r D SZ; do
  n=$((n+1)); F="$DL/layer$n.tgz"
  curl -fsSL -H "Authorization: Bearer $TOK" -o "$F" "$REG/blobs/$D" || fail "could not download layer $n"
  G="sha256:$(sha256sum "$F" | cut -d' ' -f1)"; S=$(stat -c %s "$F")
  echo "layer $n   expected $D ($SZ bytes)"
  echo "layer $n   got      $G ($S bytes)"
  [ "$G" = "$D" ] || fail "layer $n hash mismatch"
  [ "$S" = "$SZ" ] || fail "layer $n size mismatch"
done <<EOF
$LAYERS
EOF
echo "all 3 layers verified"

# 4. Extract in order, only into $ROOT, with safety checks. Any refused entry stops everything.
python3 -I - "$ROOT" "$DL/layer1.tgz" "$DL/layer2.tgz" "$DL/layer3.tgz" <<'PY' || fail "extraction refused or failed (see the error above)"
import sys, tarfile, os, stat
root = os.path.realpath(sys.argv[1])
def clean(name):
    # refuse absolute paths and any ".." part; return the normalized relative path
    if name.startswith("/") or name == "" : raise SystemExit("refused: absolute or empty path %r" % name)
    parts = [x for x in name.split("/") if x not in ("", ".")]
    if ".." in parts: raise SystemExit("refused: '..' in path %r" % name)
    return parts
def check_parents(parts):
    # every existing parent folder inside root must be a real folder, never a symlink,
    # so nothing can be written through a link to somewhere outside root
    cur = root
    for x in parts[:-1]:
        cur = os.path.join(cur, x)
        if os.path.lexists(cur) and (os.path.islink(cur) or not os.path.isdir(cur)):
            raise SystemExit("refused: %r would be written through a link or non-folder" % "/".join(parts))
for path in sys.argv[2:]:
    lay = os.path.basename(path)
    with tarfile.open(path, "r:gz") as t:
        members = t.getmembers()
        for m in members:
            parts = clean(m.name)
            if parts and parts[-1].startswith(".wh."): raise SystemExit("refused: whiteout entry in " + lay)
            if not (m.isfile() or m.isdir() or m.issym() or m.islnk()):
                raise SystemExit("refused: device, fifo or unknown entry type in " + lay)
            if m.islnk():
                clean(m.linkname)   # hard link targets must stay inside the archive tree
        for m in members:
            parts = clean(m.name)
            if not parts: continue
            check_parents(parts)
            if m.islnk():
                lp = clean(m.linkname); check_parents(lp + ['x'])
                if os.path.islink(os.path.join(root, *lp)): raise SystemExit('refused: hard link to a symlink %r' % m.name)
            dest = os.path.join(root, *parts)
            # replace an existing file or link at the final spot instead of following it
            if os.path.islink(dest) or (os.path.lexists(dest) and not os.path.isdir(dest)):
                os.unlink(dest)
            m.mode &= 0o755   # drop setuid/setgid/sticky and group/other write
            m.uid = m.gid = 0; m.uname = m.gname = ""
            t.extract(m, root, set_attrs=not m.issym(), filter="fully_trusted")
    print("extracted", lay, "(%d entries)" % len(members))
PY

BASH32="$ROOT/usr/local/bin/bash"; LD="$ROOT/lib/ld-musl-x86_64.so.1"
[ -f "$BASH32" ] && [ -f "$LD" ] || fail "bash or the musl loader is missing after extraction"
echo "bash binary sha256 $(sha256sum "$BASH32" | cut -d' ' -f1)"

# 5. Wrappers for the harness (same as v1).
mkdir -p ~/b32work/b32only ~/b32work/shims32 ~/b32work/shims32bwk
W='#!/usr/bin/bash
exec /tmp/b32/root/lib/ld-musl-x86_64.so.1 --library-path /tmp/b32/root/lib:/tmp/b32/root/usr/lib /tmp/b32/root/usr/local/bin/bash "$@"'
for d in b32only shims32 shims32bwk; do printf '%s\n' "$W" > ~/b32work/$d/bash; chmod +x ~/b32work/$d/bash; done
if [ -d ~/b32work/shims ]; then cp ~/b32work/shims/* ~/b32work/shims32/; cp ~/b32work/shims32/* ~/b32work/shims32bwk/; fi
# restore the 3.2 wrapper in case a shims copy overwrote it
for d in shims32 shims32bwk; do printf '%s\n' "$W" > ~/b32work/$d/bash; chmod +x ~/b32work/$d/bash; done
if command -v original-awk >/dev/null; then ln -sf "$(command -v original-awk)" ~/b32work/shims32bwk/awk
else echo "note: install original-awk (apt) for the BWK awk runs"; fi

V=$(~/b32work/b32only/bash --version | head -1)
echo "$V"
case "$V" in *"version 3.2.57"*) echo "OK: verified bash 3.2.57 ready in $ROOT";; *) fail "unexpected bash version";; esac
