#!/usr/bin/env bash
# Concurrency stress (docs/CONCURRENCY.md 4.2, plan item N5). Two parts:
#   1. the in-process tests `stress:` (app/app/stress_tests.blood: 30 synthetic bottles on a real disk with the
#      real thread pool, an install racing another on one prefix) repeated ROUNDS times with the verdict cache
#      off, and once under ThreadSanitizer;
#   2. two real decant processes on one prefix and the real network: they take the lock in turn, `another decant
#      is running` is the only refusal allowed, and `doctor` finds nothing afterwards. Needs PATH_TO_DECANT.
# usage: stress.sh [PATH_TO_DECANT]      env: ROUNDS (default 20), PROCESS_ROUNDS (default 5)
set -uo pipefail
cd "$(dirname "$0")/../app"
rounds=${ROUNDS:-20}
fail=0

echo "== part 1: $rounds rounds of the in-process stress tests"
export BLOOD_NO_VERDICT_CACHE=1
for i in $(seq "$rounds"); do
  blood test -k "stress:" >"/tmp/stress-round.log" 2>&1
  out=$(tail -1 /tmp/stress-round.log)
  case "$out" in
    *"failed=0"*"refused=0"*) ;;
    *) cp /tmp/stress-round.log "/tmp/stress-fail-$i.log"; echo "FAIL round $i: $out (whole output in /tmp/stress-fail-$i.log)"; fail=1; break ;;
  esac
done
[ "$fail" -eq 0 ] && echo "ok   $rounds rounds"
out=$(blood test --tsan -k "stress:" 2>&1 | tail -1)
case "$out" in
  *"failed=0"*"refused=0"*) echo "ok   under ThreadSanitizer: $out" ;;
  *) echo "FAIL under ThreadSanitizer: $out"; fail=1 ;;
esac

[ $# -ge 1 ] || { echo "== part 2 skipped: no decant given"; exit "$fail"; }
decant=$(realpath "$1")
prefix=/tmp/dtr
echo "== part 2: two decant processes on one prefix, ${PROCESS_ROUNDS:-5} rounds"
for i in $(seq "${PROCESS_ROUNDS:-5}"); do
  rm -rf "$prefix"
  "$decant" --prefix "$prefix" install jq >/tmp/dtr-a.out 2>&1 & a=$!
  "$decant" --prefix "$prefix" install tree >/tmp/dtr-b.out 2>&1 & b=$!
  wait "$a"; ra=$?; wait "$b"; rb=$?
  for side in a b; do
    r=$ra; [ "$side" = b ] && r=$rb
    if [ "$r" -ne 0 ] && ! grep -q "another decant is running" "/tmp/dtr-$side.out"; then
      echo "FAIL round $i side $side: exit $r, not a lock refusal"; head -5 "/tmp/dtr-$side.out"; fail=1
    fi
  done
  # whoever was refused runs again now that the other has let go
  "$decant" --prefix "$prefix" install jq tree >/dev/null 2>&1 || { echo "FAIL round $i: second pass failed"; fail=1; }
  [ -x "$prefix/bin/jq" ] && [ -x "$prefix/bin/tree" ] || { echo "FAIL round $i: jq or tree missing"; fail=1; }
  "$decant" --prefix "$prefix" doctor check_ledger check_loader_link check_for_broken_symlinks check_missing_deps check_for_unlinked_but_not_keg_only check_for_stray_files >/tmp/dtr-doc.out 2>&1 || { echo "FAIL round $i: doctor"; cat /tmp/dtr-doc.out; fail=1; }
done
[ "$fail" -eq 0 ] && echo "ok   two processes, no finding"
rm -rf "$prefix"
exit "$fail"
