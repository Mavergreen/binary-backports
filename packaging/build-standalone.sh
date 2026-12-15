#!/bin/sh
# platform: host-agnostic -- shipyard's stage_standalone.sh and check-standalone-archive.sh run on any host
#   usage: build-standalone.sh VERSION OUT-DIR
#          The standalone archive, the release's primary form: OUT-DIR/binary-backports-VERSION-macos-x86_64.tar.gz,
#          whose path it prints. VERSION is the release's YYYYMMDD.N. It holds tree/ as committed at
#          HEAD (the resolver in bin/, the catalog in share/binary-backports/recipes), drydock-macho-rewrite
#          thinned to x86_64 in libexec/binary-backports, and each product packaging/binary-backports.standalone-bundled
#          names (Recaulk) under deps/. Unpacked anywhere, it runs from bin/ with nothing else from Mavergreen.
#          build-pkg.sh derives the pkg from it, which requires Recaulk instead of bundling it.
#          BINARY_BACKPORTS_DRYDOCK_BINARY takes drydock-macho-rewrite from that file, and
#          BINARY_BACKPORTS_STANDALONE_BUNDLES=DIR each bundled product from DIR/SHORT, instead of their releases (for tests).
set -eu
U="usage: build-standalone.sh VERSION OUT-DIR"
[ $# -eq 2 ] || { echo "$U" >&2; exit 2; }
V=$1
OUTDIR=$2
REPO=$(cd "$(dirname "$0")/.." && pwd)
# spec: shipyard scripts/source-date-epoch.sh -- the archive's mtime is this repo's commit time
export MAVERICKS_ROOT="${MAVERICKS_ROOT:-$REPO}"
die() { echo "build-standalone: $*" >&2; exit 1; }
. "$REPO/build/msc.sh"
printf '%s\n' "$V" | grep -Eq '^[0-9]{8}\.[1-9][0-9]*$' || die "version '$V' is not YYYYMMDD.N"
work=$(mktemp -d "${TMPDIR:-/tmp}/binary-backports-standalone.XXXXXX")
trap 'rm -rf "$work"' EXIT
ROOT=$work/root
T=$ROOT/usr/local/mavergreen/binary-backports
mkdir -p "$T"
if command -v git >/dev/null 2>&1 && git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1; then
  if [ -n "$(git -C "$REPO" status --porcelain -- tree)" ]; then
    echo "build-standalone: tree/ has uncommitted changes, which this archive leaves out (it stages tree/ as committed at HEAD)" >&2
  fi
  git -C "$REPO" archive -o "$work/tree.tar" HEAD tree
  tar -xf "$work/tree.tar" -C "$work"
  rm -f "$work/tree.tar"
  cp -Rp "$work/tree/." "$T/"
  rm -rf "$work/tree"
else
  echo "build-standalone: no git here; staging tree/ as it is on disk, tracked or not" >&2
  cp -Rp "$REPO/tree/." "$T/"
fi

L=$T/libexec/binary-backports
mkdir -p "$L"
if [ -n "${BINARY_BACKPORTS_DRYDOCK_BINARY:-}" ]; then
  [ -x "$BINARY_BACKPORTS_DRYDOCK_BINARY" ] || die "BINARY_BACKPORTS_DRYDOCK_BINARY ($BINARY_BACKPORTS_DRYDOCK_BINARY) is not executable"
  cp "$BINARY_BACKPORTS_DRYDOCK_BINARY" "$L/drydock-macho-rewrite"
else
  sh "$SHIPYARD_SCRIPTS/fetch_product_tar.sh" --platform macos-universal --thin x86_64 \
    drydock "$(tr -d '[:space:]' < "$REPO/components/drydock/version")" "$T/drydock" >&2
  mv "$T/drydock/bin/drydock-macho-rewrite" "$L/drydock-macho-rewrite"
  rm -rf "$T/drydock"
fi
chmod 755 "$L/drydock-macho-rewrite"

while read -r short path || [ -n "$short" ]; do
  [ -n "$short" ] || continue
  if [ -n "${BINARY_BACKPORTS_STANDALONE_BUNDLES:-}" ]; then
    src="$BINARY_BACKPORTS_STANDALONE_BUNDLES/$short"
    [ -d "$src" ] || die "no $short in BINARY_BACKPORTS_STANDALONE_BUNDLES ($BINARY_BACKPORTS_STANDALONE_BUNDLES)"
  else
    pin="$REPO/components/$short/version"
    [ -f "$pin" ] || die "no components/$short/version to bundle $short from"
    src="$work/fetched/$short"
    mkdir -p "$work/fetched"
    sh "$SHIPYARD_SCRIPTS/fetch_product_tar.sh" --platform macos-x86_64 "$short" "$(tr -d '[:space:]' < "$pin")" "$src" >/dev/null
  fi
  mkdir -p "$T/$path"
  cp -Rp "$src/." "$T/$path/"
  rm -f "$T/$path/mavergreen.plist" "$T/$path/.mavergreen-archive-sha256" "$T/$path/.mavergreen-tree-verified"
done < "$REPO/packaging/binary-backports.standalone-bundled"

find "$ROOT" -name '._*' -delete
# platform: modern macOS tags files with com.apple.provenance, which 10.9's bsdtar flags as malformed pax attributes
if command -v xattr >/dev/null 2>&1; then
  xattr -cr "$T" 2>/dev/null || :
fi
mkdir -p "$OUTDIR"
OUT=$OUTDIR/binary-backports-$V-macos-x86_64.tar.gz
sh "$SHIPYARD_SCRIPTS/stage_standalone.sh" "$ROOT" binary-backports "$V" x86_64 "$OUT" >&2
{
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n'
  printf '  <key>product</key>\n  <string>binary-backports</string>\n  <key>requires</key>\n  <array>\n'
  while read -r short _url min || [ -n "$short" ]; do
    [ -n "$short" ] || continue
    printf '    <string>%s</string>\n' "$short${min:+&gt;=$min}"
  done < "$T/share/binary-backports/requires"
  printf '  </array>\n</dict>\n</plist>\n'
} > "$work/mavergreen.plist"
sh "$SHIPYARD_SCRIPTS/check-standalone-archive.sh" --repo "$REPO" --plist "$work/mavergreen.plist" "$OUT" >&2 \
  || { rm -f "$OUT"; die "check-standalone-archive.sh refused $OUT"; }
echo "$OUT"
