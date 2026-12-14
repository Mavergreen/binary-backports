#!/bin/sh
# platform: host-agnostic -- shipyard's pkg_read.sh reads the pkg with stevedore, gzip and cpio
#   usage: verify-pkg.sh [--stand-in-updater] PKG
#          Fails, naming the first problem, unless PKG's dev.mavergreen.binary-backports component installs
#          bin/binary-backports-resolve, executable, under usr/local/mavergreen/binary-backports/ and nothing
#          else in bin/, the updater app and its LaunchAgent, and a manifest that keeps nothing out of the
#          link farm, so the helper links the resolver into /usr/local/mavergreen/bin. The updater must carry
#          the registry's bundle id and feed, updater/ed25519_key.pub as its SUPublicEDKey, and a Mach-O
#          executable; --stand-in-updater (the tests' stand-in, which no clang22 built) skips only the
#          Mach-O check, saying so on stderr.
set -eu
stand_in=""
if [ "${1:-}" = --stand-in-updater ]; then stand_in=1; shift; fi
[ $# -eq 1 ] || { echo "usage: verify-pkg.sh [--stand-in-updater] PKG" >&2; exit 2; }
pkg=$1
[ -f "$pkg" ] || { echo "verify-pkg: no such package: $pkg" >&2; exit 1; }
REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/build/msc.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/binary-backports-verify-pkg.XXXXXX")"
trap 'rm -rf "$work"' EXIT
fail() { echo "verify-pkg: $*" >&2; exit 1; }
PR="$SHIPYARD_SCRIPTS/pkg_read.sh"
sh "$PR" expand "$pkg" "$work/x" || fail "cannot expand $pkg"
sh "$PR" list "$work/x" dev.mavergreen.binary-backports > "$work/list" || fail "cannot list the dev.mavergreen.binary-backports component"
t=./usr/local/mavergreen/binary-backports
mode() { awk -F'\t' -v p="$1" '$1 == p { print $2 }' "$work/list"; }
m="$(mode "$t/bin/binary-backports-resolve")"
[ -n "$m" ] || fail "payload lacks ${t#./}/bin/binary-backports-resolve"
case "$m" in 1007[0-7][0-7]) ;; *) fail "${t#./}/bin/binary-backports-resolve is mode $m, not an executable file" ;; esac
extra="$(sed -n "s|^$t/bin/\([^	]*\)	.*|\1|p" "$work/list" | grep -v '^binary-backports-resolve$' || :)"
[ -z "$extra" ] || fail "payload has more in ${t#./}/bin than binary-backports-resolve: $extra"
[ -n "$(mode "$t/mavergreen.plist")" ] || fail "payload lacks ${t#./}/mavergreen.plist"
UA="Library/Application Support/Mavergreen/binary-backports-updater.app"
[ -n "$(mode "./$UA/Contents/Info.plist")" ] || fail "payload lacks $UA/Contents/Info.plist"
sh "$PR" payload "$work/x" dev.mavergreen.binary-backports "$work/p" || fail "cannot unpack the dev.mavergreen.binary-backports payload"
SD="$(sh "$SHIPYARD_SCRIPTS/fetch_stevedore.sh")" || fail "cannot fetch stevedore"
ug() { "$SD" plist get "$work/p/$UA/Contents/Info.plist" "$1" 2>/dev/null || :; }
want="$(sh "$SHIPYARD_SCRIPTS/product-name.sh" updater-bundle-id binary-backports)" || fail "the registry has no updater bundle id for binary-backports"
[ "$(ug CFBundleIdentifier)" = "$want" ] || fail "the updater's CFBundleIdentifier is '$(ug CFBundleIdentifier)', not $want"
want="$(sh "$SHIPYARD_SCRIPTS/product-name.sh" feed binary-backports)" || fail "the registry has no feed for binary-backports"
[ "$(ug SUFeedURL)" = "$want" ] || fail "the updater's SUFeedURL is '$(ug SUFeedURL)', not $want"
want="$(tr -d "[:space:]" < "$REPO/updater/ed25519_key.pub")"
[ -n "$want" ] && [ "$(ug SUPublicEDKey)" = "$want" ] || fail "the updater's SUPublicEDKey is '$(ug SUPublicEDKey)', not updater/ed25519_key.pub's $want"
exe="$(ug CFBundleExecutable)"
[ -n "$exe" ] || fail "the updater's Info.plist names no CFBundleExecutable"
case "$(mode "./$UA/Contents/MacOS/$exe")" in
  1007[0-7][0-7]) ;;
  *) fail "payload lacks an executable $UA/Contents/MacOS/$exe" ;;
esac
if [ -n "$stand_in" ]; then
  echo "verify-pkg: SKIP: $UA/Contents/MacOS/$exe is not checked for Mach-O (--stand-in-updater)" >&2
else
  case "$(od -An -tx1 -N4 "$work/p/$UA/Contents/MacOS/$exe" | tr -d " \n")" in
    cffaedfe|cefaedfe|feedfacf|feedface|cafebabe|bebafeca) ;;
    *) fail "$UA/Contents/MacOS/$exe is not a Mach-O file" ;;
  esac
fi
[ -n "$(mode "./Library/LaunchAgents/dev.mavergreen.binary-backports-updatecheck.plist")" ] \
  || fail "payload lacks Library/LaunchAgents/dev.mavergreen.binary-backports-updatecheck.plist"
! sh "$PR" plist "$work/x" exports-exclude:0 >/dev/null 2>&1 || fail "the manifest has an exports-exclude, which would keep the resolver out of /usr/local/mavergreen/bin"
