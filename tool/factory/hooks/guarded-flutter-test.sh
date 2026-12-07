#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# EDIT RULE (owner, 30 Nov 2026): never rewrite this file in place; a running bash reads it as it goes.
# Write a copy, check it with bash -n, and mv it over this file.
# guarded-flutter-test.sh — `flutter test` that cannot take the Mac down.
#
# Why: on 2026-10-19 the Mac mini (16 GB, no swap configured) kernel-panicked
# three times (WindowServer watchdog, free pages ~900). Each time 4-5
# flutter_tester processes held 20-25 GB each: a test stuck in an endless
# provider rebuild loop allocates without bound, and `flutter test` runs one
# such tester per core. CI showed the same thing as "The runner has received
# a shutdown signal".
#
# What it does: runs `flutter test "$@"` (at most 3 test files at a time
# unless -j/--concurrency is given), samples the whole process tree every 2 s,
# and SIGKILLs the tree when
#   - one flutter_tester exceeds GUARD_TESTER_MB (default 3072 MB RSS), or
#   - the tree together exceeds GUARD_TOTAL_MB (default 7168 MB RSS), or
#   - the system's free-memory level (kern.memorystatus_level) drops below
#     GUARD_MIN_LEVEL percent (default 25), or
#   - the run lasts longer than GUARD_MAX_SECONDS (default 2400).
# Exit code 99 means the guard killed the run; the last output lines tell
# which test was running (pass --reporter expanded to see test names).
#
# Usage: guarded-flutter-test.sh [flutter test args...]
#        GUARD_LOG=/path/log guarded-flutter-test.sh test/features/workspace
set -u

TESTER_MB=${GUARD_TESTER_MB:-3072}
TOTAL_MB=${GUARD_TOTAL_MB:-7168}
MIN_LEVEL=${GUARD_MIN_LEVEL:-25}
MAX_SECONDS=${GUARD_MAX_SECONDS:-2400}
LOG=${GUARD_LOG:-$(mktemp -t guarded-flutter-test).log}

# Shared lock (owner, 22 Nov 2026): ONE guarded test run at a time on this Mac,
# across all sessions. Parallel runs only queued behind the memory caps, killed
# each other (exit 99/144) and starved the database VM. A second run waits here;
# the wait does not count toward GUARD_MAX_SECONDS. Set GUARD_NO_LOCK=1 to skip.
LOCK_DIR=${GUARD_LOCK_DIR:-/tmp/deskilo-guarded-test.lock}
# Owner, 24 Nov 2026: a SMALL run (1-5 single *_test.dart files) does not wait for the long lock.
# Owner, 30 Nov 2026: it takes a SECOND lane instead of no lock at all: one small run at a time, -j 1,
# entered only while free memory >= SMALL_MIN_FREE % and disk free >= SMALL_MIN_DISK_GB; otherwise it joins
# the long queue. In the small lane the run is killed earlier (level < 40 %, tree > 3.5 GB), so when memory
# runs short the small run dies first, never the long one or the Mac. A -j value no longer disqualifies.
# 30 Nov (b5): a *_test.dart path that does not exist fails at once, instead of waiting in the long queue for nothing.
for a in "$@"; do
  if [[ "$a" == *_test.dart && ! -e "$a" ]]; then echo "guarded-flutter-test: no such test file: $a (nothing queued)" >&2; exit 2; fi
done
small=0; nfiles=0; skip_next=0; small_args=()
for a in "$@"; do
  if (( skip_next )); then skip_next=0; continue; fi
  case "$a" in
    -j|--concurrency) skip_next=1 ;;
    -j*|--concurrency=*) ;;
    *_test.dart) [[ -f "$a" ]] && { nfiles=$((nfiles + 1)); small_args+=("$a"); } || nfiles=99 ;;
    *) nfiles=99 ;;
  esac
done
(( nfiles >= 1 && nfiles <= 5 )) && small=1
SMALL_LOCK=${GUARD_SMALL_LOCK_DIR:-/tmp/deskilo-guarded-small.lock}
lane=long
if [[ ${GUARD_NO_LOCK:-0} != 1 && $small == 1 ]]; then
  waited=0
  while (( waited < 600 )); do
    if mkdir "$SMALL_LOCK" 2>/dev/null; then
      free_pct=$(sysctl -n kern.memorystatus_level 2>/dev/null || echo 0)
      disk_gb=$(df -g / | awk 'NR==2 {print $4}')
      if (( free_pct >= ${SMALL_MIN_FREE:-60} && disk_gb >= ${SMALL_MIN_DISK_GB:-10} )); then
        echo $$ > "$SMALL_LOCK/pid"; echo "$PWD ${small_args[*]:0:3}" > "$SMALL_LOCK/what"
        trap 'rm -rf "$SMALL_LOCK"' EXIT
        lane=small; break
      fi
      rm -rf "$SMALL_LOCK"
      echo "guarded-flutter-test: small lane refused (free ${free_pct}% < ${SMALL_MIN_FREE:-60}% or disk ${disk_gb} GB < ${SMALL_MIN_DISK_GB:-10} GB): joining the long queue" >&2
      break
    fi
    holder=$(cat "$SMALL_LOCK/pid" 2>/dev/null)
    if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null; then rm -rf "$SMALL_LOCK"; continue; fi
    sleep 5; waited=$((waited + 5))
  done
fi
if [[ $lane == small ]]; then
  set -- --concurrency=1 "${small_args[@]}"
  TOTAL_MB=${GUARD_SMALL_TOTAL_MB:-3584}
  (( MIN_LEVEL < 40 )) && MIN_LEVEL=40
  echo "guarded-flutter-test: small lane (-j 1, kill at ${TOTAL_MB} MB or level < ${MIN_LEVEL}%)" >&2
elif [[ ${GUARD_NO_LOCK:-0} != 1 ]]; then
  waited=0
  # Owner, 6 Dec 2026 ("1yes"): a SECOND long slot, for lists of 1-30 test files only (a whole folder such as test/lint
  # crossed 40 % free beside a first run three times). While the main lock is held, a run may take slot 2 only
  # while free memory >= SLOT2_MIN_FREE % (60) and disk >= 10 GB; in slot 2 it is killed earlier (level < 40 %,
  # tree > SLOT2_TOTAL_MB, 5120), so under pressure the second run dies first, never the first run or the Mac.
  LOCK2_DIR=${GUARD_LOCK2_DIR:-/tmp/deskilo-guarded-test-2.lock}
  until mkdir "$LOCK_DIR" 2>/dev/null; do
    free_pct=$(sysctl -n kern.memorystatus_level 2>/dev/null || echo 0)
    disk_gb=$(df -g / | awk 'NR==2 {print $4}')
    if (( nfiles >= 1 && nfiles <= 30 && free_pct >= ${SLOT2_MIN_FREE:-70} && disk_gb >= 10 )); then
      h2=$(cat "$LOCK2_DIR/pid" 2>/dev/null)
      if [[ -n "$h2" ]] && ! kill -0 "$h2" 2>/dev/null; then rm -rf "$LOCK2_DIR"; fi
      if mkdir "$LOCK2_DIR" 2>/dev/null; then
        LOCK_DIR=$LOCK2_DIR; SLOT2=1
        TOTAL_MB=${SLOT2_TOTAL_MB:-5120}
        (( MIN_LEVEL < 40 )) && MIN_LEVEL=40
        echo "guarded-flutter-test: second slot (free ${free_pct}%; kill at ${TOTAL_MB} MB or level < ${MIN_LEVEL}%)" >&2
        break
      fi
    fi
    holder=$(cat "$LOCK_DIR/pid" 2>/dev/null)
    if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null; then
      rm -rf "$LOCK_DIR"; continue   # the holder died without releasing
    fi
    # Owner, 30 Nov 2026: a holder that is this run itself, or an orphan (parent 1) with no test under it, is stale.
    if [[ "$holder" == "$$" ]]; then break; fi
    if [[ -n "$holder" && "$(ps -o ppid= -p "$holder" 2>/dev/null | tr -d ' ')" == 1 ]] && ! pgrep -P "$holder" -f flutter >/dev/null 2>&1; then
      echo "guarded-flutter-test: lock holder $holder is an orphan with no test under it; releasing it" >&2
      rm -rf "$LOCK_DIR"; continue
    fi
    (( waited % 60 == 0 )) && echo "guarded-flutter-test: waiting for the shared test lock (held by pid ${holder:-?}, $(cat "$LOCK_DIR/what" 2>/dev/null)) — ${waited}s" >&2
    sleep 5; waited=$((waited + 5))
  done
  echo $$ > "$LOCK_DIR/pid"; echo "$PWD ${*:0:3}" > "$LOCK_DIR/what"
  trap 'rm -rf "$LOCK_DIR"' EXIT
fi

args=("$@")
has_concurrency=0
for a in "${args[@]+"${args[@]}"}"; do
  case "$a" in -j|-j*|--concurrency|--concurrency=*) has_concurrency=1 ;; esac
done
# 6 Dec: the second slot runs one file at a time (it killed itself at 37 % free with -j 3 beside a first run).
if [[ ${SLOT2:-0} == 1 ]]; then
  kept=()
  for a in "${args[@]+"${args[@]}"}"; do
    case "$a" in
      -j*|--concurrency*) ;;
      *) kept+=("$a") ;;
    esac
  done
  args=(--concurrency=1 "${kept[@]+"${kept[@]}"}"); has_concurrency=1
fi
[[ $has_concurrency == 0 ]] && args=(--concurrency=3 "${args[@]+"${args[@]}"}")

: >"$LOG"  # the file exists before tail starts (b5, 30 Nov: tail raced the redirect and echoed nothing)
flutter test "${args[@]}" >"$LOG" 2>&1 &
root=$!
tail -n +1 -f "$LOG" &
tailer=$!

# Prints "<tree pids> | <max tester MB> <max tester pid> <total MB>".
sample() {
  ps -axo pid=,ppid=,rss=,comm= | awk -v root="$root" '
    { pid[NR]=$1; ppid[NR]=$2; rss[NR]=$3; comm[NR]=$4; n=NR }
    END {
      inTree[root]=1; changed=1
      while (changed) { changed=0
        for (i=1;i<=n;i++) if (!(pid[i] in inTree) && (ppid[i] in inTree)) { inTree[pid[i]]=1; changed=1 } }
      total=0; maxT=0; maxP=0; list=""
      for (i=1;i<=n;i++) if (pid[i] in inTree) {
        list=list" "pid[i]; total+=rss[i]
        if (comm[i] ~ /flutter_tester/ && rss[i]>maxT) { maxT=rss[i]; maxP=pid[i] } }
      printf "%s | %d %d %d\n", list, maxT/1024, maxP, total/1024
    }'
}

kill_tree() {
  local pids=$1
  # Stop the parents first so nothing respawns, then everything.
  kill -STOP $pids 2>/dev/null
  kill -KILL $pids 2>/dev/null
}

start=$SECONDS
verdict=""
while kill -0 $root 2>/dev/null; do
  sleep 2
  line=$(sample)
  pids=${line%%|*}
  read -r maxT maxP total <<<"${line##*|}"
  level=$(sysctl -n kern.memorystatus_level 2>/dev/null || echo 100)
  if (( maxT > TESTER_MB )); then
    verdict="flutter_tester pid $maxP reached ${maxT} MB (limit ${TESTER_MB} MB)"
  elif (( total > TOTAL_MB )); then
    verdict="the test run reached ${total} MB in total (limit ${TOTAL_MB} MB)"
  elif (( level < MIN_LEVEL )); then
    verdict="system free-memory level fell to ${level}% (limit ${MIN_LEVEL}%)"
  elif (( SECONDS - start > MAX_SECONDS )); then
    verdict="the run exceeded ${MAX_SECONDS} s"
  fi
  if [[ -n $verdict ]]; then
    kill_tree "$pids"
    break
  fi
done

wait $root 2>/dev/null
status=$?
sleep 0.3
kill $tailer 2>/dev/null
wait $tailer 2>/dev/null

if [[ -n $verdict ]]; then
  echo
  echo "GUARD: killed the test run — $verdict."
  echo "GUARD: a test that grows without bound is a bug (endless rebuild or retry loop), not missing RAM."
  echo "GUARD: full log: $LOG"
  exit 99
fi
exit $status
