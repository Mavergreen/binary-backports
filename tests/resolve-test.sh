#!/bin/sh
# platform: host-agnostic -- the resolver is POSIX sh and reads nothing host-specific yet
#   usage: resolve-test.sh
#          With an empty catalog, binary-backports-resolve answers every v1 question "not mine" (exit 3,
#          nothing on stdout), and refuses any protocol but v1 (exit 2, naming it on stderr). jdk-25's hook
#          asks `binary-backports-resolve v1 PATH`, takes exit 3 as "load the original", and anything else
#          but 0 as a failure.
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
R="$H_REPO/tree/bin/binary-backports-resolve"
limit() { /usr/bin/perl -e 'alarm 20; exec @ARGV or die "exec $ARGV[0]: $!\n"' "$@"; }
printf '\317\372\355\376' > "$H/lib.dylib"

rc=0; out="$(limit sh "$R" v1 "$H/lib.dylib" 2>"$H/err")" || rc=$?
h_assert_eq "3 " "$rc $out" "an empty catalog answers v1 with exit 3 and no stdout"
h_assert_eq "" "$(cat "$H/err")" "an empty catalog's answer says nothing on stderr"

rc=0; out="$(limit sh "$R" v2 "$H/lib.dylib" 2>"$H/err")" || rc=$?
h_assert_eq "2 " "$rc $out" "protocol v2 is refused with exit 2 and no stdout"
h_assert_contains "$(cat "$H/err")" "v2" "the refusal names the protocol it was asked"

rc=0; limit sh "$R" v1 >/dev/null 2>&1 || rc=$?
h_assert_eq 2 "$rc" "v1 without a path is refused with exit 2"
h_done
