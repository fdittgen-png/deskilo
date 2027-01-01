#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Pre-PR gate v4 (owner 2 Dec "improve efficiency"): the batch runs what it touched; CI runs everything.
# Always: generators, stale, edge, analyze, lint, i18n, parity (cheap, and they catch most reds).
# A folder step runs only when the batch touched its lib/ or test/ area; FULL=1 runs every step (batches with a migration).
# New: "features" runs test/features/<X> and test/core/<Y> for every touched lib/features/<X>, lib/core/<Y>
# that no fixed step covers (the v3 gate never ran reservations, calendar, mcp, ... locally).
# -j raised where gate_timings showed min-free >= 60 % (v3's own tuning rule): recorder, demo, money 2 -> 3.
set -u
cd "${1:?worktree}" || exit 2
G=~/.claude/hooks/guarded-flutter-test.sh
SP=${LEAD_TOOLS:-$HOME/.claude/lead-tools}
LOG=${PRE_PR_LOG:-$SP/pre_pr.log}
TIMES=$SP/gate_timings.log
MEM=$SP/gate_mem.tmp
: > "$LOG"
HEAD_SHA=$(git rev-parse --short HEAD)
echo "HEAD $(git rev-parse HEAD)" | tee -a "$LOG"
echo "== run v4 $HEAD_SHA FULL=${FULL:-0} $(date '+%F %T')" >> "$TIMES"
CHANGED=$(git diff --name-only origin/master...HEAD)

( while true; do memory_pressure 2>/dev/null | awk -F': ' '/free percentage/{gsub("%","",$2); print $2}' >> "$MEM"; sleep 10; done ) &
SAMPLER=$!
trap 'kill $SAMPLER 2>/dev/null' EXIT

# touched <regex>: true when FULL=1 or a changed path matches
touched() { [ "${FULL:-0}" = 1 ] || grep -qE "$1" <<<"$CHANGED"; }

step() {
  local name=$1; shift
  if [ -n "${ONLY:-}" ] && ! [[ " $ONLY " == *" $name "* ]]; then echo "== $name (skipped, ONLY=$ONLY)" >> "$LOG"; return 0; fi
  if [ -n "${FROM:-}" ] && [ -z "${REACHED:-}" ]; then [ "$name" = "$FROM" ] && REACHED=1 || { echo "== $name (skipped, FROM=$FROM)" >> "$LOG"; return 0; }; fi
  echo "== $name" | tee -a "$LOG"
  : > "$MEM"
  local t0; t0=$(date +%s)
  "$@" >>"$LOG" 2>&1
  local rc=$?
  local dt=$(( $(date +%s) - t0 ))
  local low; low=$(sort -n "$MEM" 2>/dev/null | head -1)
  printf '%-10s %5ss  min-free %3s%%  rc %s  (%s)\n' "$name" "$dt" "${low:-?}" "$rc" "$*" >> "$TIMES"
  if [ $rc -ne 0 ]; then
    echo "STEP RED $name" | tee -a "$LOG"; REDS="$REDS $name"
    if [ "${KEEP_GOING:-1}" != 1 ] || [ $rc -eq 99 ] || [ "$name" = generators ]; then echo "PRE_PR RED$REDS" | tee -a "$LOG"; exit 1; fi
  fi
}
# skip <name>: record a step the batch did not touch
skip() { echo "== $1 (untouched)" | tee -a "$LOG"; }
REDS=""

step generators bash -c 'dart run tool/preflight.dart --base origin/master --list 2>/dev/null | grep -oE "dart run tool/[a-z_]+\.dart" | grep -v record_applied_migrations | sort -u > ${TMPDIR:-/tmp}/deskilo_gens.txt; for g in $(sed "s#dart run ##" ${TMPDIR:-/tmp}/deskilo_gens.txt) tool/build_instance.dart tool/recorder_vocabulary.dart tool/l10n_audit.dart; do dart run "$g" >/dev/null 2>&1 || { echo "generator failed: $g"; exit 1; }; done; git diff --exit-code --stat'
step stale bash -c 'dart run tool/stale_base_guard.dart --head HEAD --base origin/master --title "batch"'
step edge bash -c 'fns=$(git diff --name-only origin/master -- supabase/functions | grep -oE "^supabase/functions/[^/]+" | sort -u | grep -v _shared); git diff --quiet origin/master -- contracts/mcp || fns="$(printf "%s\n" $fns supabase/functions/deskilo-mcp | sort -u)"; for d in $fns; do [ -f "$d/index.ts" ] && { deno check --lock=supabase/functions/deno.lock --frozen --allow-import "$d/index.ts" || exit 1; }; done; deno run -A supabase/functions/_shared/catch_check.ts || exit 1; deno lint -q supabase/functions || exit 1; for d in $fns; do if ls $d/*_test.ts >/dev/null 2>&1; then deno test -A -q --lock=supabase/functions/deno.lock --frozen $d/ || exit 1; fi; done; exit 0'
step analyze dart analyze --fatal-infos
step parity "$G" -j 4 test/parity
step i18n "$G" -j 4 test/i18n
step lint "$G" -j 2 test/lint
touched '^(lib|test)/features/task_recorder/' && step recorder "$G" -j 3 test/features/task_recorder || skip recorder
touched '^(lib/app|test/app|lib/main\.dart)' && step app "$G" -j 2 test/app || skip app
touched '^(tool|test/tool)/' && step tool "$G" -j 2 test/tool || skip tool
touched '^(lib|test)/features/workspace/' && step workspace "$G" -j 4 test/features/workspace || skip workspace
touched '^(lib|test)/core/demo/' && step demo env GUARD_TOTAL_MB=8000 "$G" -j 3 test/core/demo || skip demo
touched '^(lib|test)/features/money/|^lib/core/(report|money)' && step money env GUARD_TOTAL_MB=8000 "$G" -j 3 test/features/money || skip money
touched '^(lib|test)/features/stock/' && step stock env GUARD_TOTAL_MB=8000 "$G" -j 2 test/features/stock || skip stock
# every other touched feature/core area: its own test folder
EXTRA=$(grep -oE '^(lib|test)/(features|core)/[a-z_]+' <<<"$CHANGED" | sed -E 's#^(lib|test)/#test/#' | sort -u \
  | grep -vE '^test/features/(task_recorder|workspace|money|stock)$|^test/core/demo$' | while read -r d; do [ -d "$d" ] && echo "$d"; done)
[ -n "$EXTRA" ] && step features "$G" -j 3 $EXTRA || skip features
touched '^lib/.*/presentation/|^lib/(l10n|app|ui)/|^lib/core/ui/|^test/ux/' && step ux env GUARD_TESTER_MB=4500 "$G" -j 1 test/ux || skip ux
[ -n "$REDS" ] && { echo "PRE_PR RED$REDS" | tee -a "$LOG"; exit 1; }
echo "PRE_PR GREEN $HEAD_SHA" | tee -a "$LOG"
