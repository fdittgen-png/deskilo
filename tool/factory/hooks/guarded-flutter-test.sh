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
#   - the tree together exceeds GUARD_TOTAL_MB (default 5120 MB RSS; 7168 until 22 Dec 2026), or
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
TOTAL_MB=${GUARD_TOTAL_MB:-5120}
MIN_LEVEL=${GUARD_MIN_LEVEL:-25}
MAX_SECONDS=${GUARD_MAX_SECONDS:-2400}
LOG=${GUARD_LOG:-$(mktemp -t guarded-flutter-test).log}

# 22 Dec 2026 (Coordinator, after four panics in an hour): the second long slot is off, and every run takes its memory from
# the one budget of this Mac (~/.claude/lane-tools/ram.py) before it starts. GUARD_NO_SLOT2=0 brings the slot back.
GUARD_NO_SLOT2=${GUARD_NO_SLOT2:-1}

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
# 21 Dec (Coordinator): an option that changes only what is printed, named or waited for no longer sends a small run into
# the long queue ("--reporter compact" did); it is kept. `unbundled` counts the test files that would each get a process.
small=0; nfiles=0; skip_next=0; keep_next=0; small_args=(); small_opts=(); unbundled=0
for a in "$@"; do
  if (( skip_next )); then skip_next=0; continue; fi
  if (( keep_next )); then keep_next=0; small_opts+=("$a"); continue; fi
  case "$a" in
    -j|--concurrency) skip_next=1 ;;
    -j*|--concurrency=*) ;;
    --reporter|-r|--file-reporter|--name|--plain-name|--timeout) small_opts+=("$a"); keep_next=1 ;;
    --reporter=*|--file-reporter=*|--name=*|--plain-name=*|--timeout=*|--no-pub) small_opts+=("$a") ;;
    *_test.dart) unbundled=$((unbundled + 1)); [[ -f "$a" ]] && { nfiles=$((nfiles + 1)); small_args+=("$a"); } || nfiles=99 ;;
    *) nfiles=99; [[ -d "$a" ]] && unbundled=$((unbundled + $(find "$a" -name '*_test.dart' | wc -l))) ;;
  esac
done
# no path at all means the whole suite of the folder this runs in
if (( nfiles == 0 && unbundled == 0 )) && [[ -d test ]]; then unbundled=$(find test -name '*_test.dart' | wc -l | tr -d ' '); fi
# 21 Dec (Coordinator): 59 runs of 100 files or more took 1,037 of a day's 1,728 test minutes, and the lanes waited 709
# minutes for the lock. The same files in a few bundled entry files need a fifth of the time, so a long list goes there.
if (( unbundled > ${GUARD_MAX_FILES:-40} )) && [[ ${GUARD_BUNDLED:-0} != 1 ]]; then
  echo "guarded-flutter-test: $unbundled test files, one process each, is too slow for the shared Mac (limit ${GUARD_MAX_FILES:-40}). Nothing was run." >&2
  echo "  Same files, a fifth of the time:  bash ~/.claude/lane-tools/tests.sh <the same files or folders>" >&2
  exit 2
fi
(( nfiles >= 1 && nfiles <= 5 )) && small=1
# 22 Dec (Dev3): this file opens the whole app in many cases and needs 3.6 GB alone, just over the small lane's limit, so it
# ended without a verdict. It goes to the long lane, which books more and keeps its own limits. No limit was raised.
case " $* " in *nested_languages_test.dart*) small=0 ;; esac
# Two places since 24 Dec (Coordinator): with one, the 650 small runs of eight hours stood in line for each other (1,541
# minutes for 5 to 30 seconds of work each) while half of the memory budget lay free. ram.py still decides what the memory
# holds; the level here only keeps out a run that the small lane's own limit (40 %) would stop at once.
SMALL_PLACES=("${GUARD_SMALL_LOCK_DIR:-/tmp/deskilo-guarded-small.lock}" "${GUARD_SMALL_LOCK2_DIR:-/tmp/deskilo-guarded-small-2.lock}")
lane=long
if [[ ${GUARD_NO_LOCK:-0} != 1 && $small == 1 ]]; then
  waited=0
  while (( waited < 600 )); do
    SMALL_LOCK=""
    for place in "${SMALL_PLACES[@]}"; do
      if mkdir "$place" 2>/dev/null; then SMALL_LOCK=$place; break; fi
      holder=$(cat "$place/pid" 2>/dev/null)
      if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null; then   # the holder died without releasing
        rm -rf "$place"
        if mkdir "$place" 2>/dev/null; then SMALL_LOCK=$place; break; fi
      fi
    done
    if [[ -n "$SMALL_LOCK" ]]; then
      free_pct=$(sysctl -n kern.memorystatus_level 2>/dev/null || echo 0)
      disk_gb=$(df -g / | awk 'NR==2 {print $4}')
      if (( free_pct >= ${SMALL_MIN_FREE:-45} && disk_gb >= ${SMALL_MIN_DISK_GB:-10} )); then
        echo $$ > "$SMALL_LOCK/pid"; echo "$PWD ${small_args[*]:0:3}" > "$SMALL_LOCK/what"
        trap 'rm -rf "$SMALL_LOCK"' EXIT
        lane=small; break
      fi
      rm -rf "$SMALL_LOCK"
      echo "guarded-flutter-test: small lane refused (free ${free_pct}% < ${SMALL_MIN_FREE:-45}% or disk ${disk_gb} GB < ${SMALL_MIN_DISK_GB:-10} GB): joining the long queue" >&2
      break
    fi
    sleep 3; waited=$((waited + 3))
  done
fi
if [[ $lane == small ]]; then
  set -- --concurrency=1 "${small_opts[@]+"${small_opts[@]}"}" "${small_args[@]}"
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
  # 14 Dec (Fable, owner-delegated): waiting long runs are served in order: GUARD_PRIORITY=1 (a blocked item's fix)
  # first, then oldest first. Tickets of dead waiters are dropped.
  QDIR=/tmp/deskilo-guard-queue; mkdir -p "$QDIR"
  # 22 Dec (Coordinator): a run of 1-5 files that found no room in the small lane is served first as well: it needs half a
  # minute, and a single test file waited ten minutes behind three long lists.
  TICKET="$QDIR/$([[ ${GUARD_PRIORITY:-0} == 1 || $small == 1 ]] && echo 0 || echo 1)-$(date +%s)-$$"; : > "$TICKET"
  trap 'rm -f "$TICKET"' EXIT
  head_of_queue() { local t p; for t in $(ls "$QDIR" | sort); do p=${t##*-}; kill -0 "$p" 2>/dev/null || { rm -f "$QDIR/$t"; continue; }; [[ "$QDIR/$t" == "$TICKET" ]]; return; done; return 0; }
  until head_of_queue && mkdir "$LOCK_DIR" 2>/dev/null; do
    free_pct=$(sysctl -n kern.memorystatus_level 2>/dev/null || echo 0)
    disk_gb=$(df -g / | awk 'NR==2 {print $4}')
    # 14 Dec (Fable): slot 2 also takes LONG runs (a whole test/lint), when >= 5 GB memory is free at its start.
    free_mb=$(vm_stat | awk -v pg="$(sysctl -n hw.pagesize)" '/Pages free|Pages inactive|Pages speculative/ {gsub(/\./,"",$NF); s+=$NF} END{printf "%d", s*pg/1048576}')
    if [[ ${GUARD_NO_SLOT2:-0} != 1 ]] && head_of_queue && (( free_mb >= ${SLOT2_MIN_FREE_MB:-5120} && disk_gb >= 10 )); then
      h2=$(cat "$LOCK2_DIR/pid" 2>/dev/null)
      if [[ -n "$h2" ]] && ! kill -0 "$h2" 2>/dev/null; then rm -rf "$LOCK2_DIR"; fi
      if mkdir "$LOCK2_DIR" 2>/dev/null; then
        LOCK_DIR=$LOCK2_DIR; SLOT2=1
        TOTAL_MB=${SLOT2_TOTAL_MB:-5120}
        MIN_LEVEL=${SLOT2_MIN_LEVEL:-15}
        echo "guarded-flutter-test: second slot (free ${free_mb} MB; kill at ${TOTAL_MB} MB or level < ${MIN_LEVEL}%; re-queued if stopped)" >&2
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
  rm -f "$TICKET"
  echo $$ > "$LOCK_DIR/pid"; echo "$PWD ${*:0:3}" > "$LOCK_DIR/what"
  trap 'rm -rf "$LOCK_DIR"' EXIT
fi

# Last step before the start, after every lock: whoever holds memory must not wait for anything else.
# 24 Dec (Coordinator): a small run books 2900 MB, no longer 3400 (900 looks at small runs: half use up to 2400, nine of
# ten up to 3000, the most was 4000): with the source rules at 1200 two of them fit into the 7 GB, which stay as they are.
need=4500; [[ $lane == small ]] && need=2900
if ! python3 "$HOME/.claude/lane-tools/ram.py" take "tests-$lane" "$need" $$ "${GUARD_RAM_WAIT:-1500}" >&2; then
  echo "GUARD: killed the test run — no room in memory for $need MB; nothing was run, no verdict."
  exit 99
fi

args=("$@")
has_concurrency=0
for a in "${args[@]+"${args[@]}"}"; do
  case "$a" in -j|-j*|--concurrency|--concurrency=*) has_concurrency=1 ;; esac
done
# 6 Dec: the second slot runs one file at a time (it killed itself at 37 % free with -j 3 beside a first run).
if [[ ${SLOT2:-0} == 1 ]]; then
  # 22 Dec (Coordinator): a value written as a word of its own ("--concurrency 3") goes with its option; left behind, it
  # was read as a test path and turned the run red.
  kept=(); drop_next=0
  for a in "${args[@]+"${args[@]}"}"; do
    if (( drop_next )); then drop_next=0; continue; fi
    case "$a" in
      -j|--concurrency) drop_next=1 ;;
      -j*|--concurrency=*) ;;
      *) kept+=("$a") ;;
    esac
  done
  args=(--concurrency=2 "${kept[@]+"${kept[@]}"}"); has_concurrency=1   # 14 Dec: -j 2 (a whole lint at -j 1 is too slow)
fi
[[ $has_concurrency == 0 ]] && args=(--concurrency=3 "${args[@]+"${args[@]}"}")
# 11 Dec (Lead): one hung test held the shared lock 40 min at 0 % CPU (usb_serial_posix_test) and queued every lane.
# Every test gets a per-test timeout (GUARD_TEST_TIMEOUT, default 120s) unless the caller passes --timeout.
has_timeout=0
for a in "${args[@]+"${args[@]}"}"; do case "$a" in --timeout|--timeout=*) has_timeout=1 ;; esac; done
[[ $has_timeout == 0 ]] && args=(--timeout="${GUARD_TEST_TIMEOUT:-120s}" "${args[@]+"${args[@]}"}")

: >"$LOG"  # the file exists before tail starts (b5, 30 Nov: tail raced the redirect and echoed nothing)
# 18 Dec (b5's report): a run started from the WRONG directory runs that worktree's tests and returns their verdict.
# Name the directory first and last, so a caller can see whose tests these were.
echo "guarded-flutter-test: running in $PWD: ${args[*]: -3}" >&2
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
  local pids=$1 left name
  # 23 Dec (Coordinator): a run stopped here cannot remove its own compiled files, 400 to 850 MB each time (eleven of them
  # took 5.5 GB in twenty minutes). The folders its programs name are remembered before the stop and removed after it.
  left=$(ps -o args= -p "$(echo $pids | tr ' ' ',')" 2>/dev/null | grep -o 'flutter_tools\.[A-Za-z0-9]*' | sort -u)
  # Stop the parents first so nothing respawns, then everything.
  kill -STOP $pids 2>/dev/null
  kill -KILL $pids 2>/dev/null
  sleep 1
  for name in $left; do rm -rf "${TMPDIR:?}/$name"; done
}

start=$SECONDS
verdict=""
# 11 Dec: a run whose log gains no byte for GUARD_STALL_SECONDS (300) is hung (a blocked native read ignores --timeout).
STALL=${GUARD_STALL_SECONDS:-300}; last_size=-1; last_change=$SECONDS
while kill -0 $root 2>/dev/null; do
  sleep 2
  line=$(sample)
  pids=${line%%|*}
  read -r maxT maxP total <<<"${line##*|}"
  level=$(sysctl -n kern.memorystatus_level 2>/dev/null || echo 100)
  eff_total=$TOTAL_MB; eff_level=$MIN_LEVEL
  # 23 Dec (Coordinator): 87 runs in 15 hours were stopped 5 to 540 MB above their limit, with 40 to 75 % of the memory free,
  # and had to run again. While at least GUARD_ROOM_LEVEL percent (50) is free, a run may go a fifth above its limit (long
  # 6144 MB, small 4300 MB). Below that the limit holds as before, and a run that grows without end still stops at once.
  (( level >= ${GUARD_ROOM_LEVEL:-50} )) && eff_total=$(( TOTAL_MB * 6 / 5 ))
  if [[ ${SLOT2:-0} != 1 && $lane == long && -d /tmp/deskilo-guarded-test-2.lock ]]; then
    (( eff_total > 5120 )) && eff_total=5120; (( eff_level > 10 )) && eff_level=10
  fi
  if (( maxT > TESTER_MB )); then
    verdict="flutter_tester pid $maxP reached ${maxT} MB (limit ${TESTER_MB} MB)"
  elif (( total > eff_total )); then
    verdict="the test run reached ${total} MB in total (limit ${eff_total} MB)"
  elif (( level < eff_level )); then
    verdict="system free-memory level fell to ${level}% (limit ${eff_level}%)"; pressure=1
  elif (( SECONDS - start > MAX_SECONDS )); then
    verdict="the run exceeded ${MAX_SECONDS} s"
  fi
  size=$(stat -f %z "$LOG" 2>/dev/null || echo 0)
  if (( size != last_size )); then last_size=$size; last_change=$SECONDS
  elif [[ -z $verdict ]] && (( SECONDS - last_change > STALL )); then
    verdict="no output for ${STALL} s: a test is hung (last line: $(tail -1 "$LOG" | cut -c1-160))"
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

if [[ -n $verdict && ${SLOT2:-0} == 1 && ${pressure:-0} == 1 ]]; then
  # 14 Dec (Fable): the younger (slot-2) run stopped under memory pressure is re-queued, never lost: it frees its
  # slot and waits again for the main lock (slot 2 barred for this retry).
  echo; echo "GUARD: slot 2 stopped under memory pressure ($verdict); re-queued for the main lock"
  rm -rf "$LOCK_DIR"; kill "$tailer" 2>/dev/null
  GUARD_NO_SLOT2=1 exec "$0" "$@"
fi
if [[ -n $verdict ]]; then
  echo
  echo "GUARD: killed the test run — $verdict."
  echo "GUARD: a test that grows without bound is a bug (endless rebuild or retry loop), not missing RAM."
  echo "GUARD: full log: $LOG"
  exit 99
fi
echo "guarded-flutter-test: exit $status for $PWD" >&2
exit $status
