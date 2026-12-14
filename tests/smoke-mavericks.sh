#!/bin/sh
# platform: macOS-only -- runs the resolver the pkg installed, as the 10.9 acceptance job does after installing it
#   usage: smoke-mavericks.sh VERSION
#          Checks the installed pkg: its manifest names binary-backports at VERSION, the helper linked
#          /usr/local/mavergreen/bin/binary-backports-resolve to the installed resolver, which is root-owned
#          (jdk-25's hook refuses any other) and answers a v1 question about /usr/lib/libz.dylib "not mine"
#          (exit 3) while the catalog is empty. Uses only what stock 10.9 has: no git, no python3.
#          Without VERSION, or with no binary-backports installed, it exits 77.
set -eu
P=/usr/local/mavergreen/binary-backports
L=/usr/local/mavergreen/bin/binary-backports-resolve
want="${1:-}"
[ -n "$want" ] || { echo "smoke-mavericks: no VERSION given, so there is no installed pkg to check -- skipping"; exit 77; }
[ -f "$P/mavergreen.plist" ] || { echo "smoke-mavericks: no binary-backports installed at $P -- skipping"; exit 77; }
fails=0
fail() { echo "FAIL: $*" >&2; fails=$((fails+1)); }
limit() { /usr/bin/perl -e 'alarm 20; exec @ARGV or die "exec $ARGV[0]: $!\n"' "$@"; }

got="$(/usr/libexec/PlistBuddy -c 'Print :version' "$P/mavergreen.plist" 2>&1)" || got="(unreadable: $got)"
[ "$got" = "$want" ] || fail "the installed manifest's version is $got, expected $want"
got="$(/usr/bin/readlink "$L" 2>&1)" || got="(no link: $got)"
case "$got" in *binary-backports/bin/binary-backports-resolve) ;; *) fail "$L links to $got, not the installed resolver" ;; esac
owner="$(/usr/bin/stat -f %Su "$P/bin/binary-backports-resolve" 2>&1)" || owner="(unreadable: $owner)"
[ "$owner" = root ] || fail "$P/bin/binary-backports-resolve is owned by $owner, and jdk-25's hook asks only a root-owned resolver"
rc=0; out="$(limit "$L" v1 /usr/lib/libz.dylib < /dev/null 2>&1)" || rc=$?
[ "$rc $out" = "3 " ] || fail "the resolver answered libz with exit $rc and '$out', not exit 3 and nothing"

[ "$fails" -eq 0 ] || { echo "smoke-mavericks: $fails failure(s)" >&2; exit 1; }
echo "ok: binary-backports $want installed, its resolver linked, root-owned and answering v1"
