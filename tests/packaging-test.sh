#!/bin/sh
# platform: host-agnostic -- shipyard's stage_standalone.sh, pkg_read.sh and stevedore build and read the pkg on any host;
#   the install steps run against a temporary target root, never "/"
#   usage: packaging-test.sh
#          Builds the standalone archive and the pkg derived from it, at a stand-in version, and checks
#          both: the archive passes check-standalone-archive.sh and holds tree/ as committed; the pkg
#          installs bin/binary-backports-resolve under usr/local/mavergreen/binary-backports/, its manifest
#          keeps nothing out of the link farm, and installed into a scratch root, linking it puts the
#          resolver in /usr/local/mavergreen/bin, where it answers v1 questions. The archive carries
#          drydock-macho-rewrite in libexec/binary-backports and bundles Recaulk under deps/; the pkg carries
#          the first and requires the second. Stand-ins replace both releases here.
#          BINARY_BACKPORTS_UPDATER_APP names an binary-backports-updater.app built by shipyard's build_updater.sh; without it
#          the pkg carries a stand-in with the registry's identity, the family key and a script for its
#          executable, and verify-pkg.sh's Mach-O check of the executable is skipped, saying so. A
#          stand-in carrying another key must fail verify-pkg.sh.
set -eu
# platform: stock 10.9 (the acceptance job's guest) has no git without the Command Line Tools, and this test lists tree/ with it
git -C "$(dirname "$0")/.." rev-parse --git-dir > /dev/null 2>&1 || { echo "packaging-test: git cannot read this checkout here -- skipping"; exit 77; }
. "$(dirname "$0")/lib/harness.sh"
h_setup
. "$H_REPO/build/msc.sh"
PR="$SHIPYARD_SCRIPTS/pkg_read.sh"
SD="$(sh "$SHIPYARD_SCRIPTS/fetch_stevedore.sh")"
# spec: shipyard scripts/mavergreen.sh -- without PlistBuddy, link reads each manifest with $STEVEDORE
STEVEDORE=$SD; export STEVEDORE
limit() { /usr/bin/perl -e 'alarm 120; exec @ARGV or die "exec $ARGV[0]: $!\n"' "$@"; }

V=20261010.1
SAN="binary-backports-$V-macos-x86_64.tar.gz"

stand_in() {
  mkdir -p "$1/binary-backports-updater.app/Contents/MacOS"
  printf '#!/bin/sh\n' > "$1/binary-backports-updater.app/Contents/MacOS/binary-backports-updater"
  chmod 755 "$1/binary-backports-updater.app/Contents/MacOS/binary-backports-updater"
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' \
    "<key>CFBundleIdentifier</key><string>$(sh "$SHIPYARD_SCRIPTS/product-name.sh" updater-bundle-id binary-backports)</string>" \
    "<key>SUFeedURL</key><string>$(sh "$SHIPYARD_SCRIPTS/product-name.sh" feed binary-backports)</string>" \
    "<key>SUPublicEDKey</key><string>$2</string><key>CFBundleExecutable</key><string>binary-backports-updater</string>" \
    "<key>CFBundleShortVersionString</key><string>$V</string><key>CFBundleVersion</key><string>$V</string>" \
    '</dict></plist>' > "$1/binary-backports-updater.app/Contents/Info.plist"
}
KEY="$(tr -d '[:space:]' < "$H_REPO/updater/ed25519_key.pub")"
APP="${BINARY_BACKPORTS_UPDATER_APP:-}"
VF=""
if [ -z "$APP" ]; then
  stand_in "$H/updater" "$KEY"
  APP="$H/updater/binary-backports-updater.app"
  VF=--stand-in-updater
  echo "SKIP: no BINARY_BACKPORTS_UPDATER_APP, so the pkg carries a stand-in updater and verify-pkg.sh does not check its executable is Mach-O" >&2
fi

printf '#!/bin/sh\nexit 1\n' > "$H/drydock-macho-rewrite"; chmod 755 "$H/drydock-macho-rewrite"
mkdir -p "$H/bundles/recaulk/lib"; printf 'stand-in\n' > "$H/bundles/recaulk/lib/libRecaulkObjC.dylib"
BINARY_BACKPORTS_DRYDOCK_BINARY="$H/drydock-macho-rewrite" BINARY_BACKPORTS_STANDALONE_BUNDLES="$H/bundles"
export BINARY_BACKPORTS_DRYDOCK_BINARY BINARY_BACKPORTS_STANDALONE_BUNDLES

git -C "$H_REPO" ls-files tree/bin | sed 's|^tree/bin/||' | LC_ALL=C sort > "$H/commands"
h_assert_eq binary-backports-resolve "$(cat "$H/commands")" "tree/bin holds the resolver alone"

rc=0; sa="$(limit sh "$H_REPO/packaging/build-standalone.sh" "$V" "$H/dist" 2>"$H/bs.err")" || rc=$?
h_assert_eq 0 "$rc" "build-standalone.sh builds the archive: $(cat "$H/bs.err")"
h_assert_eq "$H/dist/$SAN" "$sa" "build-standalone.sh prints the archive's path, and only that"
rc=0; out="$(limit sh "$SHIPYARD_SCRIPTS/check-standalone-archive.sh" --repo "$H_REPO" "$H/dist/$SAN" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "check-standalone-archive.sh accepts the archive: $out"
tar -tzf "$H/dist/$SAN" 2>/dev/null | sed 's|/$||' | LC_ALL=C sort > "$H/sa.list" || :
{ git -C "$H_REPO" ls-files tree | sed "s|^tree/||"
  printf '%s\n' libexec/binary-backports/drydock-macho-rewrite deps/recaulk/lib/libRecaulkObjC.dylib
} | awk '{ p = $0; print p; while (sub(/\/[^\/]*$/, "", p)) print p }' | sed "s|^|binary-backports-$V/|" \
  | { cat; echo "binary-backports-$V"; } | LC_ALL=C sort -u > "$H/sa.want"
rc=0; d="$(diff "$H/sa.want" "$H/sa.list" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "the archive is binary-backports-$V/ holding tree/ as committed, drydock and the bundled Recaulk: $d"

rc=0; pkg="$(BINARY_BACKPORTS_UPDATER_APP="$APP" limit sh "$H_REPO/packaging/build-pkg.sh" "$V" "$H/dist" "$H/dist/$SAN" 2>"$H/bp.err")" || rc=$?
h_assert_eq 0 "$rc" "build-pkg.sh derives the pkg from the archive: $(cat "$H/bp.err")"
h_assert_eq "$H/dist/binary-backports-$V.pkg" "$pkg" "build-pkg.sh prints the pkg's path, and only that"
rc=0; out="$(limit sh "$H_REPO/packaging/verify-pkg.sh" $VF "$H/dist/binary-backports-$V.pkg" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "verify-pkg.sh accepts the pkg: $out"
if [ -n "$VF" ]; then
  rc=0; out="$(limit sh "$H_REPO/packaging/verify-pkg.sh" "$H/dist/binary-backports-$V.pkg" 2>&1)" || rc=$?
  h_assert_eq "1 verify-pkg: Library/Application Support/Mavergreen/binary-backports-updater.app/Contents/MacOS/binary-backports-updater is not a Mach-O file" "$rc $out" "without --stand-in-updater, verify-pkg.sh refuses an updater that is not Mach-O"
fi
stand_in "$H/badkey" "AAAA$KEY"
rc=0; BINARY_BACKPORTS_UPDATER_APP="$H/badkey/binary-backports-updater.app" limit sh "$H_REPO/packaging/build-pkg.sh" "$V" "$H/badkey/dist" "$H/dist/$SAN" >/dev/null 2>&1 || rc=$?
h_assert_eq 0 "$rc" "build-pkg.sh builds a pkg around an updater with another key"
rc=0; out="$(limit sh "$H_REPO/packaging/verify-pkg.sh" --stand-in-updater "$H/badkey/dist/binary-backports-$V.pkg" 2>&1)" || rc=$?
h_assert_contains "$rc $out" "1 verify-pkg: the updater's SUPublicEDKey is 'AAAA$KEY'" "verify-pkg.sh refuses an updater whose SUPublicEDKey is not updater/ed25519_key.pub"

sh "$PR" expand "$H/dist/binary-backports-$V.pkg" "$H/x" 2>/dev/null || :
sh "$PR" list "$H/x" dev.mavergreen.binary-backports > "$H/list" 2>/dev/null || :
sed -n 's|^\./usr/local/mavergreen/binary-backports/bin/\([^/	]*\)	1007[0-7][0-7].*|\1|p' "$H/list" | LC_ALL=C sort > "$H/pkg.commands"
rc=0; d="$(diff "$H/commands" "$H/pkg.commands" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "the pkg installs the resolver, executable, under usr/local/mavergreen/binary-backports/bin/: $d"
h_assert_eq "" "$(grep '/binary-backports/deps' "$H/list" || :)" "the pkg leaves out the bundled Recaulk"
h_assert_contains "$(cat "$H/list")" "./usr/local/mavergreen/binary-backports/libexec/binary-backports/drydock-macho-rewrite	1007" "the pkg carries drydock-macho-rewrite, executable"
h_assert_eq "recaulk>=20261214.1" "$(sh "$PR" plist "$H/x" requires:0 2>&1)" "the manifest requires Recaulk"
h_assert_eq "dev.mavergreen.binary-backports
binary-backports
$V" "$(sh "$PR" plist "$H/x" identifier product version 2>&1)" "the manifest names binary-backports at $V"
rc=0; sh "$PR" plist "$H/x" exports-exclude:0 >/dev/null 2>&1 || rc=$?
h_assert_eq 1 "$rc" "the manifest keeps nothing out of the link farm"
h_assert_eq "distribution os-version-min 10.9.5" "$(sh "$PR" facts "$H/dist/binary-backports-$V.pkg" 2>/dev/null | grep '^distribution os-version-min ' || :)" "the pkg's install floor is 10.9.5"

ROOT="$H/root"; mkdir -p "$ROOT/usr/local/mavergreen/recaulk"
printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' '<key>product</key><string>recaulk</string>' \
  '<key>version</key><string>20261214.1</string>' '</dict></plist>' > "$ROOT/usr/local/mavergreen/recaulk/mavergreen.plist"
C="$H/x/binary-backports-component.pkg"; B="$H/x/mavergreen-base.pkg"
rc=0
# platform: shipyard's preinstall reads a required product's version with /usr/libexec/PlistBuddy, which
#           Linux lacks; there it runs on a Mac only (shipyard asked to read it with $STEVEDORE, 2026-12-14)
pre() { [ ! -x /usr/libexec/PlistBuddy ] || sh "$C/Scripts/preinstall" pkg dest "$ROOT"; }
{ pre \
  && sh "$PR" payload "$H/x" dev.mavergreen.base "$ROOT" \
  && sh "$PR" payload "$H/x" dev.mavergreen.binary-backports "$ROOT" \
  && sh "$B/Scripts/postinstall" pkg dest "$ROOT" \
  && sh "$C/Scripts/postinstall" pkg dest "$ROOT"; } > "$H/install.log" 2>&1 || rc=$?
h_assert_eq 0 "$rc" "the pkg's install scripts run against a scratch root: $(cat "$H/install.log")"
rc=0; out="$(limit "$ROOT/usr/local/bin/mavergreen" --root "$ROOT" link binary-backports 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "mavergreen --root ROOT link binary-backports succeeds: $out"
h_assert_eq "../binary-backports/bin/binary-backports-resolve" "$(readlink "$ROOT/usr/local/mavergreen/bin/binary-backports-resolve" 2>&1 || :)" "linking binary-backports puts the resolver in /usr/local/mavergreen/bin"
rc=0; out="$(limit sh "$ROOT/usr/local/mavergreen/bin/binary-backports-resolve" v1 /usr/lib/libz.dylib 2>&1)" || rc=$?
h_assert_eq "3 " "$rc $out" "the linked resolver answers v1 with 'not mine' for a library no recipe covers"
h_done
