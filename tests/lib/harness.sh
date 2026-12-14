#!/bin/sh
# platform: host-agnostic
#   usage: . "$(dirname "$0")/lib/harness.sh"; h_setup; ... h_assert_* ...  h_setup installs the EXIT trap; h_teardown removes $H and fails the test if any assert failed.
#          A test's last line is h_done: a test that exits 0 without reaching it died partway, and fails.
#          asserts must not run inside $(...) or a pipeline: their failure count would be lost.

H_FAILS=0
H_REPO="$(cd "$(dirname "$0")/.." && pwd)"

h_setup() {
  H_DONE=0
  trap h_teardown EXIT
  H="$(mktemp -d "${TMPDIR:-/tmp}/binary-backports test.XXXXXX")"
  H="$(cd "$H" && pwd -P)"
  export H
}

h_done() { H_DONE=1; }

h_teardown() {
  _h_rc="${1:-$?}"
  [ -n "${H-}" ] && rm -rf "$H"
  [ "$_h_rc" -eq 0 ] || exit "$_h_rc"
  # platform: bash 3.2, 10.9's /bin/sh, hands the EXIT trap a status of 0 when an unset variable under
  #           set -u kills the script, so only the missing h_done shows that the test died
  if [ "${H_DONE:-0}" -ne 1 ]; then
    echo "FAIL: the test exited before h_done, so it died partway (an unset variable, under set -u?)" >&2
    exit 1
  fi
  [ "${H_FAILS:-0}" -eq 0 ] || exit 1
}

h_assert_eq() {
  if [ "$1" != "$2" ]; then
    echo "FAIL: $3" >&2
    echo "  expected: $1" >&2
    echo "  actual:   $2" >&2
    H_FAILS=$((H_FAILS+1))
  fi
}

h_assert_contains() {
  case "$1" in
    *"$2"*) ;;
    *) echo "FAIL: $3" >&2; echo "  missing: $2" >&2; echo "  in: $1" >&2; H_FAILS=$((H_FAILS+1)) ;;
  esac
}
