#!/usr/bin/env bash
# Ctrl-C against a real decant and the real network. A cold install of wget takes seconds, so a signal sent
# after a second lands while it downloads. What must hold (docs/ARCHITECTURE.md 5.4):
#   one SIGINT or SIGTERM  stops at the next safe point: exit 130, a message, nothing half done, a rerun finishes
#   two SIGINTs            end the process at once: exit 130, and the next command sweeps what was left
# usage: interrupt.sh PATH_TO_DECANT
set -uo pipefail
decant=$1
prefix=/tmp/dti
fail=0

check() { # description condition-exit-status
  if [ "$2" -eq 0 ]; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi
}

# start NAME: a cold install in the background; sets PID and ERR, and returns once a bottle is being downloaded,
# so that the signal lands on a step in progress (a slow runner can spend a second just planning)
start() {
  rm -rf "$prefix"; ERR=/tmp/dti-$1.err
  "$decant" --prefix "$prefix" install wget >/dev/null 2>"$ERR" &
  PID=$!
  for _ in $(seq 400); do
    [ -n "$(ls "$prefix/tmp" 2>/dev/null)" ] && return 0
    kill -0 "$PID" 2>/dev/null || return 1
    sleep 0.05
  done
  return 1
}

# finishes: the rerun installs wget and doctor finds nothing wrong
finishes() {
  "$decant" --prefix "$prefix" install wget >/dev/null 2>&1 && [ -e "$prefix/bin/wget" ] && "$decant" --prefix "$prefix" doctor check_ledger check_loader_link check_for_broken_symlinks check_missing_deps check_for_unlinked_but_not_keg_only check_for_stray_files >/dev/null 2>&1
}

for sig in INT TERM; do
  start "one-$sig"; check "one $sig: a download was under way" $?; kill -"$sig" "$PID"; wait "$PID"; rc=$?
  check "one $sig: exit 130 (got $rc)" $(( rc != 130 ))
  grep -q "interrupted: " "$ERR"; check "one $sig: the message says what was left" $?
  [ ! -e "$prefix/bin/wget" ]; check "one $sig: wget is not half installed" $?
  finishes; check "one $sig: a rerun finishes and doctor is clean" $?
done

start two; check "two INT: a download was under way" $?; kill -INT "$PID"; sleep 0.1; kill -INT "$PID"
t0=$(date +%s%N); wait "$PID"; rc=$?; waited=$(( ($(date +%s%N) - t0) / 1000000 ))
check "two INT: exit 130 (got $rc)" $(( rc != 130 ))
check "two INT: gone within 500 ms (took $waited ms)" $(( waited > 500 ))
grep -q "stopped" "$ERR"; check "two INT: says stopped" $?
finishes; check "two INT: a rerun finishes and doctor is clean" $?

exit $fail
