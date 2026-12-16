#!/usr/bin/env bash
# Test runner: bash test/run.sh [area...]
# Exit codes of a test subshell: 0 = passed, 3 = skipped, anything else = failed.
set -u

REPO=$(cd -P -- "${BASH_SOURCE[0]%/*}/.." && pwd -P) || exit 1
export REPO

# shellcheck source=test/lib.sh
. "$REPO/test/lib.sh"

passed=0
failed=0
skipped=0

areas=()
if [ "$#" -gt 0 ]; then
  for a in "$@"; do
    [ -f "$REPO/test/cases/$a.sh" ] || {
      printf '%s\n' "run.sh: no such area: $a" >&2
      exit 1
    }
    areas+=("$a")
  done
else
  for f in "$REPO"/test/cases/*.sh; do
    [ -e "$f" ] || continue
    a=${f##*/}
    areas+=("${a%.sh}")
  done
fi

run_test() {
  local t=$1 rc msg
  TEST_N=$((TEST_N + 1))
  rm -f -- "$TEST_ROOT/result.msg"
  (
    reset_env
    "$t"
  ) >"$TEST_ROOT/test.log" 2>&1
  rc=$?
  msg=
  [ -f "$TEST_ROOT/result.msg" ] && msg=$(<"$TEST_ROOT/result.msg")
  case $rc in
    0)
      passed=$((passed + 1))
      printf '%s\n' "ok $t"
      ;;
    3)
      skipped=$((skipped + 1))
      printf '%s\n' "skip $t: $msg"
      ;;
    *)
      failed=$((failed + 1))
      printf '%s\n' "FAIL $t: ${msg:-exit $rc}"
      if [ -s "$TEST_ROOT/test.log" ]; then
        sed 's/^/    | /' "$TEST_ROOT/test.log"
      fi
      ;;
  esac
}

for area in ${areas[@]+"${areas[@]}"}; do
  # shellcheck source=/dev/null
  . "$REPO/test/cases/$area.sh"
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    run_test "$t"
    unset -f "$t"
  done < <(compgen -A function test_ | LC_ALL=C "$T_SORT")
done

printf '%s\n' "$passed passed, $failed failed, $skipped skipped"
[ "$failed" -eq 0 ]
