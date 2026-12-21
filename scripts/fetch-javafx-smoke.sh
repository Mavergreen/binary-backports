#!/bin/sh
# platform: host-agnostic -- runs on the CI runner, before the 10.9 guest starts, so the guest needs no network
#   usage: sh scripts/fetch-javafx-smoke.sh DEPS JDKSRC
#          Fetches, verified, what on-mavericks-javafx installs and runs: the Recaulk this repo pins and
#          jdk-25's latest release pkg into DEPS; that release's source tree at its tag into JDKSRC; and,
#          with JDKSRC's own scripts/fetch-javafx-smoke.sh, the JavaFX jars and SDK its smoke runs into
#          DEPS/javafx. jdk-25's latest, not a pin: it is the JDK users run these recipes under, and a
#          pin would make each jdk-25 release rebuild this product.
set -eu
[ "$#" -eq 2 ] || { echo "usage: sh scripts/fetch-javafx-smoke.sh DEPS JDKSRC" >&2; exit 2; }
here="$(cd "$(dirname "$0")/.." && pwd)"
die() { echo "fetch-javafx-smoke: $*" >&2; exit 1; }
[ -n "${SHIPYARD_SCRIPTS:-}" ] || die "SHIPYARD_SCRIPTS is unset"
mkdir -p "$1" "$2"
r="$(tr -d '[:space:]' < "$here/components/recaulk/version")"
sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" recaulk "$r" "recaulk-$r.pkg" "$1" >/dev/null || die "could not fetch Recaulk $r"
tag="$(gh api repos/Mavergreen/jdk-25/releases/latest --jq .tag_name)" || die "could not find jdk-25's latest release"
sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" jdk-25 "$tag" "jdk-${tag}.pkg" "$1" >/dev/null || die "could not fetch jdk-25 $tag"
gh api "repos/Mavergreen/jdk-25/tarball/$tag" > "$1/jdk-25-src.tar.gz" || die "could not fetch jdk-25's source at $tag"
tar -xzf "$1/jdk-25-src.tar.gz" -C "$2" --strip-components 1 || die "could not unpack jdk-25's source at $tag"
rm -f "$1/jdk-25-src.tar.gz"
sh "$2/scripts/fetch-javafx-smoke.sh" "$1/javafx" || die "could not fetch jdk-25 $tag's JavaFX smoke inputs"
echo "jdk-25 $tag"
