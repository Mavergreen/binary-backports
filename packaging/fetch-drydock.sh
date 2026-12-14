#!/bin/sh
# platform: host-agnostic
#   usage: fetch-drydock.sh VERSION OUTDIR
#          Copied from antigravity-cli (deviation: a shared fetch of drydock's macOS binary belongs in shipyard,
#          whose fetch_product_tar.sh cannot take drydock's v-prefixed tags; asked of shipyard 2026-12-14).
#          DRYDOCK_RELEASES overrides the base URL that holds vVERSION/drydock-VERSION.pkg and vVERSION/SHA256SUMS;
#          the binary is extracted from the pkg's dev.mavergreen.drydock component.
set -eu
. "$(dirname "$0")/../build/msc.sh"
. "$SHIPYARD_SCRIPTS/mavericks_fetch.sh"
. "$SHIPYARD_SCRIPTS/lib/mach-nm.sh"
[ $# -eq 2 ] || { echo "usage: fetch-drydock.sh VERSION OUTDIR" >&2; exit 2; }
ver="$1"; out="$2"
asset="drydock-$ver.pkg"
bin=drydock-macho-rewrite
id=dev.mavergreen.drydock
base="${DRYDOCK_RELEASES:-https://github.com/Mavergreen/drydock/releases/download}/v$ver"
[ -d "$out" ] || { echo "no such directory: $out" >&2; exit 1; }
tmp="$(mktemp -d "$out/.fetch.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
shipyard_curl "$base/SHA256SUMS" "$tmp/SHA256SUMS" || { echo "could not fetch $base/SHA256SUMS" >&2; exit 1; }
shipyard_curl "$base/$asset" "$tmp/$asset" || { echo "could not fetch $base/$asset" >&2; exit 1; }
want="$(awk -v a="$asset" '$2 == a || $2 == "*" a { print $1; exit }' "$tmp/SHA256SUMS")"
[ -n "$want" ] || { echo "$asset is not listed in $base/SHA256SUMS" >&2; exit 1; }
got="$(shasum -a 256 "$tmp/$asset" | cut -d' ' -f1)"
[ "$got" = "$want" ] || { echo "$asset does not match $base/SHA256SUMS (wanted $want, got $got)" >&2; exit 1; }
mkdir "$tmp/root"
sh "$(dirname "$0")/extract-component.sh" "$tmp/$asset" "$id" "$tmp/root"
src="$tmp/root/usr/local/mavergreen/drydock/bin/$bin"
[ -f "$src" ] || { echo "$asset component $id has no usr/local/mavergreen/drydock/bin/$bin" >&2; exit 1; }
# spec: SKILL.md "x86_64 by default" -- binary-backports only runs drydock on 10.9 x86_64, so thin out arm64 here
lipo_bin="$(shipyard_mach_tool lipo)"
if ! command -v "$lipo_bin" >/dev/null 2>&1; then
  cl="$(sh "$SHIPYARD_SCRIPTS/fetch_clang22.sh" "$SHIPYARD_SCRIPTS/../components/clang22")"
  lipo_bin="$cl/bin/llvm-lipo"
fi
if "$lipo_bin" -info "$src" 2>/dev/null | grep -q '^Architectures'; then
  "$lipo_bin" -thin x86_64 "$src" -output "$tmp/$bin"
  src="$tmp/$bin"
fi
chmod +x "$src"
mv -f "$src" "$out/$bin"
