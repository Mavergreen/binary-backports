#!/bin/sh
# platform: host-agnostic -- shipyard's build_updater.sh builds with clang22 on Linux, a modern Mac and 10.9
#   usage: build-updater.sh VERSION OUT-DIR
#          Builds OUT-DIR/binary-backports-updater.app, x86_64 at 10.9, through shipyard's build_updater.sh with the
#          clang22 release components/clang22 pins and the family key in updater/ed25519_key.pub, and
#          prints its path. The build logs go to stderr.
set -eu
[ $# -eq 2 ] || { echo "usage: build-updater.sh VERSION OUT-DIR" >&2; exit 2; }
REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/build/msc.sh"
exec sh "$SHIPYARD_SCRIPTS/build_updater.sh" --product binary-backports --display-name "Mavericks Binary Backports" \
  --confirm-title "Binary Backports updated" \
  --confirm-body "Binary Backports was updated. Programs started from now on use the new recipes." \
  --pubkey "$REPO/updater/ed25519_key.pub" --version "$1" --clang22-pin "$REPO/components/clang22" \
  --arch x86_64 --generic-icon --out-dir "$2"
