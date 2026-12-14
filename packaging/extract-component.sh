#!/bin/sh
# platform: host-agnostic
#   usage: extract-component.sh PKG IDENTIFIER DESTDIR
#          Expands PKG (flat or product archive), selects the component whose PackageInfo declares
#          identifier IDENTIFIER, and unpacks its gzip+cpio Payload into the existing directory DESTDIR.
#          Exits 1, naming IDENTIFIER, when PKG has no such component, the component has no payload,
#          or its payload cannot be unpacked.
set -eu
[ $# -eq 3 ] || { echo "usage: extract-component.sh PKG IDENTIFIER DESTDIR" >&2; exit 2; }
pkg="$1"; id="$2"; dest="$3"
[ -f "$pkg" ] || { echo "extract-component: no such package: $pkg" >&2; exit 1; }
[ -d "$dest" ] || { echo "extract-component: no such directory: $dest" >&2; exit 1; }
. "$(dirname "$0")/../build/msc.sh"
sh "$SHIPYARD_SCRIPTS/pkg_read.sh" payload "$pkg" "$id" "$dest"
