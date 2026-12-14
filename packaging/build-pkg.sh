#!/bin/sh
# platform: host-agnostic -- shipyard's stage_pkg_from_archive.sh, stage_product.sh, build_component_pkg.sh and set_install_floor.sh run on any host
#   usage: build-pkg.sh VERSION OUT-DIR STANDALONE-ARCHIVE
#          VERSION is the pkg's own YYYYMMDD.N. The pkg is derived from the standalone archive
#          build-standalone.sh made for VERSION: shipyard's stage_pkg_from_archive.sh checks it and
#          stages its tree under /usr/local/mavergreen/binary-backports, leaving out what the archive bundles:
#          the pkg requires each product share/binary-backports/requires names (Recaulk) instead. The helper
#          links bin/binary-backports-resolve into /usr/local/mavergreen/bin, where jdk-25's hook asks it.
#          With the updater build-updater.sh makes (or BINARY_BACKPORTS_UPDATER_APP, an binary-backports-updater.app built
#          elsewhere, for the tests) it is wrapped in a 10.9.5-floored product archive,
#          OUT-DIR/binary-backports-VERSION.pkg, whose path it prints.
set -eu
U="usage: build-pkg.sh VERSION OUT-DIR STANDALONE-ARCHIVE"
[ $# -eq 3 ] || { echo "$U" >&2; exit 2; }
V=$1
OUTDIR=$2
SA=$3
REPO=$(cd "$(dirname "$0")/.." && pwd)
# spec: shipyard scripts/source-date-epoch.sh -- the pkg's mtime is this repo's commit time
export MAVERICKS_ROOT="${MAVERICKS_ROOT:-$REPO}"
die() { echo "build-pkg: $*" >&2; exit 1; }
. "$REPO/build/msc.sh"
printf '%s\n' "$V" | grep -Eq '^[0-9]{8}\.[1-9][0-9]*$' || die "version '$V' is not YYYYMMDD.N"
[ "${SA##*/}" = "binary-backports-$V-macos-x86_64.tar.gz" ] || die "$SA is not binary-backports-$V-macos-x86_64.tar.gz"
[ -f "$SA" ] || die "no standalone archive at $SA"
work=$(mktemp -d "${TMPDIR:-/tmp}/binary-backports-pkg.XXXXXX")
trap 'rm -rf "$work"' EXIT
ROOT=$work/root
mkdir -p "$ROOT"
APP="${BINARY_BACKPORTS_UPDATER_APP:-}"
if [ -z "$APP" ]; then
  APP="$(sh "$REPO/packaging/build-updater.sh" "$V" "$work/updater")" || die "the updater did not build"
fi
[ -d "$APP" ] || die "no updater $APP"
tar -xzf "$SA" -C "$work" "binary-backports-$V/share/binary-backports/requires" || die "$SA holds no share/binary-backports/requires"
set --
while read -r short _url min || [ -n "$short" ]; do
  [ -n "$short" ] || continue
  set -- "$@" --requires "$short${min:+>=$min}"
done < "$work/binary-backports-$V/share/binary-backports/requires"
[ $# -gt 0 ] || die "the archive's share/binary-backports/requires names no product"
REQS="$*"
sh "$SHIPYARD_SCRIPTS/stage_pkg_from_archive.sh" --repo "$REPO" "$@" \
  "$SA" "$REPO/packaging/binary-backports.standalone-bundled" "$ROOT" >&2
find "$ROOT" -name '._*' -delete
# shellcheck disable=SC2086
set -- $REQS
sh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage "$ROOT" --product binary-backports --name "Binary Backports for Mavericks" --version "$V" \
  --slim-host libexec/binary-backports/drydock-macho-rewrite "$@" --scripts-out "$work/scripts" --updater-app "$APP" >&2
sh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root "$ROOT" --identifier dev.mavergreen.binary-backports \
  --version "$V" --install-location / --scripts "$work/scripts" --out "$work/binary-backports-component.pkg" >&2
mkdir -p "$OUTDIR"
OUT=$OUTDIR/binary-backports-$V.pkg
sh "$SHIPYARD_SCRIPTS/set_install_floor.sh" --identifier dev.mavergreen.binary-backports --title "Binary Backports for Mavericks" \
  --component "$work/binary-backports-component.pkg" --out "$OUT" --require-scripts --host-arch x86_64 >&2
echo "$OUT"
