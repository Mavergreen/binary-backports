#!/bin/sh
# platform: host-agnostic -- reads the catalog's text files with POSIX sh and awk
#   usage: recipes-test.sh [RECIPES-DIR]
#          Every recipe directory in the catalog (tree/share/binary-backports/recipes, or RECIPES-DIR) is
#          well formed, as binary-backports-resolve reads it: set.recipe names an origin, each member line
#          a file, a 64-hex SHA-256 and a script, each pattern line a file, a string and a script, and each
#          bytes line two hex strings of one length. Every script it names exists and every script in
#          the directory is named. A script names Recaulk only as @recaulk@, never by an absolute path.
# spec: tree/bin/binary-backports-resolve -- the set.recipe format
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
C="${1:-$H_REPO/tree/share/binary-backports/recipes}"
n=0
for d in "$C"/*/; do
  d=${d%/}; r=${d##*/}; n=$((n + 1))
  h_assert_eq yes "$([ -f "$d/set.recipe" ] && echo yes || echo no)" "$r has a set.recipe"
  [ -f "$d/set.recipe" ] || continue
  bad=$(awk '
    $1 == "origin"  { o++; if (NF != 4) print NR ": origin wants NAME VERSION URL"; next }
    $1 == "member"  { if (NF != 4 || $3 !~ /^[0-9a-f]+$/ || length($3) != 64) print NR ": member wants FILE SHA256 SCRIPT"; next }
    $1 == "pattern" { if (NF != 4) print NR ": pattern wants FILE STRING SCRIPT"; next }
    $1 == "decline" { if (NF < 3) print NR ": decline wants FILE and why"; next }
    $1 == "bytes"   { if (NF != 4 || $3 !~ /^([0-9a-f][0-9a-f])+$/ || $4 !~ /^([0-9a-f][0-9a-f])+$/ || length($3) != length($4)) print NR ": bytes wants FILE OLDHEX NEWHEX of one length"; next }
    NF { print NR ": unknown line \"" $1 "\"" }
    END { if (o != 1) print "wants one origin line, has " o + 0 }
  ' "$d/set.recipe")
  h_assert_eq "" "$bad" "$r/set.recipe is well formed"
  named=$(awk '$1 == "member" || $1 == "pattern" { print $4 }' "$d/set.recipe" | LC_ALL=C sort -u)
  have=$(cd "$d" && for f in *.dd; do [ -f "$f" ] && echo "$f"; done | LC_ALL=C sort -u)
  h_assert_eq "$have" "$named" "$r: the scripts set.recipe names are the scripts it has"
  abs=$(cd "$d" && grep -l 'mavergreen/recaulk\|scratchpad\|/private/tmp' *.dd 2>/dev/null || :)
  h_assert_eq "" "$abs" "$r: scripts name Recaulk only as @recaulk@"
done
h_assert_eq yes "$([ "$n" -gt 0 ] && echo yes || echo no)" "the catalog has at least one recipe"
h_done
