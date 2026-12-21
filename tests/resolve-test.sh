#!/bin/sh
# platform: host-agnostic -- the resolver is POSIX sh and stock perl; drydock is a stand-in here
#   usage: resolve-test.sh
#          binary-backports-resolve v1 PATH answers jdk-25's hook: the path of a 10.9-fixed copy (exit 0),
#          or "not mine" (exit 3, nothing on stdout), or a refusal (exit 2) for any protocol but v1.
#          Recipes, drydock, Recaulk, the cache and the OS version are pointed at fixtures with the BB_*
#          knobs; the hook clears the environment, so they are inert in use.
# spec: jdk-25 .superpowers/specs/2026-12-09-native-refit-design.md "The fixes product"
set -eu
# platform: the resolver answers only from a cache no other user can write, up to /; a per-user TMPDIR
#           may be mode 777 without the sticky bit (this 10.9 host's is), while /tmp is root's and sticky
TMPDIR=/tmp
. "$(dirname "$0")/lib/harness.sh"
h_setup
R="$H_REPO/tree/bin/binary-backports-resolve"
limit() { /usr/bin/perl -e 'alarm 60; exec @ARGV or die "exec $ARGV[0]: $!\n"' "$@"; }
sha() { if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1"; else sha256sum "$1"; fi | cut -d' ' -f1; }

mkdir -p "$H/bin" "$H/src" "$H/recipes/fx" "$H/recaulk/lib" "$H/home"
cat > "$H/bin/drydock" <<'EOF'
#!/bin/sh
s=$(cat)
case "$s" in *MISSING*) echo "drydock: matched nothing" >&2; exit 1 ;; esac
echo x >> "$H/dd-calls"
[ -z "${FAKE_DD_SLEEP:-}" ] || sleep "$FAKE_DD_SLEEP"
{ cat "$1"; printf '%s\n' "--fixed--" "$s"; } > "$2"
EOF
chmod +x "$H/bin/drydock"
recaulk_version() {
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n  <key>product</key>\n  <string>recaulk</string>\n  <key>version</key>\n  <string>%s</string>\n</dict>\n</plist>\n' "$1" > "$H/recaulk/mavergreen.plist"
}
recaulk_version 20261214.1

mach() { printf '\317\372\355\376'; printf '%s' "$1"; }
floor() { printf '\110\203\376\013\174\007\165\114'; }
{ mach "fx/glass/mac/libA.dylib v1 "; floor; } > "$H/src/libA.dylib"
mach "fx/prism/mac/libB.dylib v1" > "$H/src/libB.dylib"
mach "something else entirely" > "$H/src/libZ.dylib"
mach "fx/metal/mac/libD.dylib v1" > "$H/src/libD.dylib"
mkdir -p "$H/src2" "$H/src3"
{ mach "fx/glass/mac/libA.dylib v2, a later upstream "; floor; } > "$H/src2/libA.dylib"
mach "fx/odd/mac/libC.dylib" > "$H/src2/libC.dylib"
{ mach "fx/glass/mac/libA.dylib v3 "; floor; floor; } > "$H/src3/libA.dylib"

echo 'dylib replace /System/Library/Frameworks/Network.framework/Versions/A/Network @recaulk@/lib/libRecaulkObjC.dylib' > "$H/recipes/fx/libA.dd"
echo 'target 10.9' > "$H/recipes/fx/libB.dd"
echo 'target 10.9' > "$H/recipes/fx/libD.dd"
echo 'dylib replace /MISSING/Network @recaulk@/lib/libRecaulkObjC.dylib' > "$H/recipes/fx/libC.dd"
cat > "$H/recipes/fx/set.recipe" <<EOF
origin fx 1.0 https://example.invalid/fx
member libA.dylib $(sha "$H/src/libA.dylib") libA.dd
member libB.dylib $(sha "$H/src/libB.dylib") libB.dd
pattern libA.dylib fx/glass/mac/libA.dylib libA.dd
pattern libC.dylib fx/odd/mac/libC.dylib libC.dd
bytes libA.dylib 4883fe0b7c07754c 4883fe0b9090754c
member libD.dylib $(sha "$H/src/libD.dylib") libD.dd
pattern libD.dylib fx/metal/mac/libD.dylib libD.dd
decline libD.dylib needs Metal, which 10.9 lacks; its caller falls back when it fails to load
EOF

export BB_RECIPES="$H/recipes" BB_DRYDOCK="$H/bin/drydock" BB_RECAULK="$H/recaulk" BB_CACHE="$H/cache" \
  BB_OS_VERSION=10.9.5 HOME="$H/home"
calls() { if [ -f "$H/dd-calls" ]; then wc -l < "$H/dd-calls" | tr -d ' '; else echo 0; fi; }
ask() { rc=0; out="$(limit sh "$R" "$@" 2>"$H/err")" || rc=$?; }
count() { perl -0777 -ne 'BEGIN { $p = pack "H*", shift } print scalar(() = /\Q$p\E/g)' "$1" "$2"; }

ask v1 "$H/src/libA.dylib"
h_assert_eq 0 "$rc" "a known binary is answered with exit 0"
case "$out" in "$H/cache/"*/libA.dylib) ok=yes ;; *) ok="no: $out" ;; esac
h_assert_eq yes "$ok" "the answer is a file under the cache, named as the original"
A1=$out
h_assert_contains "$(cat "$A1" 2>/dev/null)" "--fixed--" "the answer is drydock's output"
h_assert_contains "$(cat "$A1" 2>/dev/null)" "$H/recaulk/lib/libRecaulkObjC.dylib" "@recaulk@ is rendered as the installed Recaulk"

h_assert_eq "1 0" "$(count 4883fe0b9090754c "$A1" 2>/dev/null) $(count 7c07754c "$A1" 2>/dev/null)" \
  "the recipe's bytes line turned glass's jl into two NOPs"

# spec: tree/bin/binary-backports-resolve -- a cache directory another user can write is never answered from
AD=${A1%/*}
chmod o+w "$AD"
ask v1 "$H/src/libA.dylib"
h_assert_eq "3 " "$rc $out" "a cache directory others can write is not answered from"
chmod o-w "$AD"

# spec: tree/bin/binary-backports-resolve -- a lock whose holder died before writing its pid is taken over once it is old
rm -f "$A1"; mkdir "$AD/.lock"; touch -t 202001010000 "$AD/.lock"
t0=$(date +%s); ask v1 "$H/src/libA.dylib"; t1=$(date +%s)
h_assert_eq "0 yes" "$rc $([ $((t1 - t0)) -lt 20 ] && echo yes || echo "no: $((t1 - t0)) s")" \
  "an old lock with no pid is taken over at once"

n=$(calls); ask v1 "$H/src/libA.dylib"
h_assert_eq "0 $A1 $n" "$rc $out $(calls)" "a second ask answers the cached copy without running drydock"

[ -f "$A1" ] && echo junk >> "$A1"; ask v1 "$H/src/libA.dylib"
h_assert_eq "0 $A1" "$rc $out" "a tampered cached copy is still answered at its path"
h_assert_eq "" "$(grep -a junk "$A1" 2>/dev/null || :)" "the tampered copy was rebuilt, not answered"

ask v1 "$H/src/libB.dylib"
h_assert_eq "0 $(dirname "$A1")/libB.dylib" "$rc $out" "two members from one directory answer from one directory"

ask v1 "$H/src/libZ.dylib"
h_assert_eq "3 " "$rc $out" "a binary no recipe covers is not mine"

ask v2 "$H/src/libA.dylib"
h_assert_eq "2 " "$rc $out" "protocol v2 is refused with exit 2"
h_assert_contains "$(cat "$H/err")" "v2" "the refusal names the protocol it was asked"
ask v1 src/libA.dylib
h_assert_eq "2 " "$rc $out" "a relative path is refused with exit 2"
ask v1 "$H/src/absent.dylib"
h_assert_eq "3 " "$rc $out" "a path that is not a file is not mine"

recaulk_version 20270101.1; ask v1 "$H/src/libA.dylib"; recaulk_version 20261214.1
h_assert_eq 0 "$rc" "a resolve after a Recaulk update succeeds"
if [ "$(dirname "$out")" != "$(dirname "$A1")" ]; then d=fresh; else d=same; fi
h_assert_eq fresh "$d" "a Recaulk update gives a fresh cache directory"

# platform: bash 3.2 as sh keeps an assignment made before a function call, so these set and restore it
n=$(calls); BB_OS_VERSION=10.15.7; ask v1 "$H/src/libA.dylib"; BB_OS_VERSION=10.9.5
h_assert_eq "3  $n" "$rc $out $(calls)" "above 10.9 nothing is rewritten"
BB_OS_VERSION=10.10; ask v1 "$H/src/libA.dylib"; BB_OS_VERSION=10.9.5
h_assert_eq "3 " "$rc $out" "10.10 is above 10.9"

ask v1 "$H/src2/libA.dylib"
h_assert_eq 0 "$rc" "a binary matching a recipe's pattern beyond its known hashes is rewritten by default"
h_assert_eq 1 "$(count 4883fe0b9090754c "$out" 2>/dev/null)" "the pattern match gets the recipe's bytes line too"
h_assert_contains "$(cat "$H/home/Library/Logs/Mavergreen/binary-backports.log" 2>/dev/null)" "untested" \
  "the first use of an untested rewrite is logged"

before=$(calls)
ask v1 "$H/src/libD.dylib"
h_assert_eq "3 " "$rc $out" "a declined library is not mine, though it is also a member and a pattern"
h_assert_eq "$before" "$(calls)" "a declined library never reaches drydock"

ask v1 "$H/src2/libC.dylib"
h_assert_eq "3 " "$rc $out" "a pattern match whose recipe drydock refuses is not mine"
h_assert_contains "$(cat "$H/home/Library/Logs/Mavergreen/binary-backports.log" 2>/dev/null)" "refused: $H/src2/libC.dylib" \
  "a refused untested rewrite is logged, so a crash in its original has a clue"

ask v1 "$H/src3/libA.dylib"
h_assert_eq "3 " "$rc $out" "a bytes line matching more than once is not mine"

KO="$H/home/Library/Application Support/Mavergreen/binary-backports/known-only"
mkdir -p "$(dirname "$KO")"; : > "$KO"
ask v1 "$H/src2/libA.dylib"
h_assert_contains "$(cat "$H/home/Library/Logs/Mavergreen/binary-backports.log" 2>/dev/null)" "known-only: $H/src2/libA.dylib" \
  "a binary known-only turns away is logged"
rm -rf "$H/cache"; ask v1 "$H/src2/libA.dylib"
h_assert_eq "3 " "$rc $out" "with known-only set, a binary beyond the known hashes is not mine"
ask v1 "$H/src/libA.dylib"
h_assert_eq 0 "$rc" "with known-only set, a known binary is still answered"
rm -f "$KO"

layout() {
  rm -rf "$H/$1"; mkdir -p "$H/$1/binary-backports/bin" "$H/$1/binary-backports/share/binary-backports" "$H/$1/binary-backports/libexec/binary-backports" "$H/$1/$2/recaulk"
  cp "$R" "$H/$1/binary-backports/bin/"
  cp -R "$H/recipes" "$H/$1/binary-backports/share/binary-backports/recipes"
  cp "$H/bin/drydock" "$H/$1/binary-backports/libexec/binary-backports/drydock-macho-rewrite"
  cp "$H/recaulk/mavergreen.plist" "$H/$1/$2/recaulk/"
}
layout pkg .; layout sa binary-backports/deps
for l in pkg sa; do
  rc=0; out="$(unset BB_RECIPES BB_DRYDOCK BB_RECAULK; limit sh "$H/$l/binary-backports/bin/binary-backports-resolve" v1 "$H/src/libA.dylib" 2>"$H/err")" || rc=$?
  h_assert_eq 0 "$rc" "$l layout: the resolver finds its recipes, drydock and Recaulk on its own: $(cat "$H/err")"
  [ "$l" = pkg ] && rk="$H/pkg/recaulk" || rk="$H/sa/binary-backports/deps/recaulk"
  h_assert_contains "$(cat "$out" 2>/dev/null)" "$rk/lib/libRecaulkObjC.dylib" "$l layout: @recaulk@ names the Recaulk it found"
done
rm -f "$H/sa/binary-backports/deps/recaulk/mavergreen.plist"; printf 'v1' > "$H/sa/binary-backports/deps/recaulk/libRecaulkObjC.dylib"
rc=0; out="$(unset BB_RECIPES BB_DRYDOCK BB_RECAULK; limit sh "$H/sa/binary-backports/bin/binary-backports-resolve" v1 "$H/src/libA.dylib" 2>"$H/err")" || rc=$?
h_assert_eq 0 "$rc" "a bundled Recaulk without its manifest is still used: $(cat "$H/err")"

rm -rf "$H/cache"
( r=0; FAKE_DD_SLEEP=1 limit sh "$R" v1 "$H/src/libA.dylib" > "$H/c1" 2>/dev/null || r=$?; echo $r > "$H/c1.rc" ) &
( r=0; FAKE_DD_SLEEP=1 limit sh "$R" v1 "$H/src/libA.dylib" > "$H/c2" 2>/dev/null || r=$?; echo $r > "$H/c2.rc" ) &
wait
h_assert_eq "0 0" "$(cat "$H/c1.rc") $(cat "$H/c2.rc")" "two resolves started together both succeed"
h_assert_eq "$(cat "$H/c1")" "$(cat "$H/c2")" "two resolves started together answer the same path"
if [ -s "$H/c1" ] && cmp -s "$(cat "$H/c1")" "$A1"; then same=yes; else same=no; fi
h_assert_eq yes "$same" "the copy both answered is complete"
h_done
