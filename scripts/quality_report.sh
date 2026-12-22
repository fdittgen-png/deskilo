#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #1244 — renders the quality table from the rows each discipline job
# wrote, and IS the gate: a red row fails the run, and the summary above
# it already says which discipline.
#
# #1446 C0 — the table is complete or it is red. `.github/quality-manifest.psv`
# names every row the report must contain; a row that is missing (the job
# died, a step was renamed, an artifact was lost) fails the run, and so
# does a row the manifest does not know. `skipped` passes only for a row
# the manifest marks conditional — one that legitimately waits on an
# earlier row of its job — never for a discipline that simply did not run.
#
# Rows arrive as `name|outcome|evidence`, one per line, in any number of
# `.psv` files under report/.
set -uo pipefail

DIR=${1:-report}
MANIFEST=${2:-.github/quality-manifest.psv}
OUT="$DIR/quality-report.md"
rows=$(cat "$DIR"/*.psv 2>/dev/null || true)

if [ -z "$rows" ]; then
  echo "::error::no discipline reported a row — every job died before writing one"
  exit 1
fi
[ -f "$MANIFEST" ] || { echo "::error::$MANIFEST not found — the report cannot know what is expected"; exit 1; }

status=0
expected=$(grep -vE '^[[:space:]]*(#|$)' "$MANIFEST" | cut -d'|' -f1)
conditional=$(grep -vE '^[[:space:]]*(#|$)' "$MANIFEST" | awk -F'|' '$4 == "conditional" {print $1}')
# A coverage row may say `not_measured` only on a run the workflow ran without
# coverage (TEST_COVERAGE=off: a dispatched train/* or check/* run). Any other
# run, a pull request or master above all, keeps the coverage gate: there the
# outcome is red.
coverage_rows=$(grep -vE '^[[:space:]]*(#|$)' "$MANIFEST" | awk -F'|' '$4 == "coverage" {print $1}')
not_measured_ok() { [ "${TEST_COVERAGE:-on}" = "off" ] && grep -qxF "$1" <<<"$coverage_rows"; }
# A tests row may say `not_in_scope` only when every shard its tests live in
# sat outside the run's scope. Two records must agree on that: QUALITY_SCOPE
# (the scope quality.yml's scope job COMPUTED from the change: `full` on every
# run but a dispatched train/* or check/* run, never typed by a dispatcher)
# and report/plan.json (the code job's plan, which marks each shard that scope
# excludes `skippedByScope`). Every plan file the row's manifest paths cover
# must sit in a shard the plan skipped AND the computed scope leaves out (the
# gate shard is never out), and at least one file must be covered. A full
# run, a missing or unreadable plan, a plan for the full run, or one covered
# file in a shard that ran: red. Only a row derived from the test streams
# (kind `tests`) can be out of scope.
tests_rows=$(grep -vE '^[[:space:]]*(#|$)' "$MANIFEST" | awk -F'|' '$3 == "tests" {print $1}')
paths_of() { grep -vE '^[[:space:]]*(#|$)' "$MANIFEST" | awk -F'|' -v n="$1" '$1 == n {print $5}'; }
# `shard|skipped|runs` and the file, one line per planned file; empty when the
# plan is missing, unreadable or for the full run.
plan_files=$( [ -f "$DIR/plan.json" ] && jq -r 'select(.scope != "full") | .shards[]
  | .id as $id | (if .skippedByScope == true then "skipped" else "runs" end) as $s
  | .files[] | "\($id)|\($s)|\(.)"' "$DIR/plan.json" 2>/dev/null || true)
not_in_scope_ok() {
  [ -n "${QUALITY_SCOPE:-}" ] && [ "${QUALITY_SCOPE}" != "full" ] || return 1
  grep -qxF "$1" <<<"$tests_rows" || return 1
  local paths; paths=$(paths_of "$1")
  [ -n "$paths" ] && [ -n "$plan_files" ] || return 1
  awk -F'|' -v paths="$paths" -v scope=",${QUALITY_SCOPE// /}," '
    BEGIN { n = split(paths, p, ",") }
    {
      covered = 0
      for (i = 1; i <= n; i++) {
        q = p[i]
        if (q == "") continue
        if (substr(q, length(q)) == "/") { if (index($3, q) == 1) covered = 1 }
        else if ($3 == q || index($3, q "/") == 1) covered = 1
      }
      if (!covered) next
      found = 1
      if ($2 != "skipped" || $1 == "gate" || index(scope, "," $1 ",") > 0) bad = 1
    }
    END { exit (found && !bad) ? 0 : 1 }' <<<"$plan_files"
}
# #1446 C2 — a row may say `not_applicable` only for a job the checked-in
# classifier stood down, and the classifier's own verdict travels as
# report/classification.txt. A row claiming it without that evidence fails.
stood_down=$( [ -f "$DIR/classification.txt" ] && awk -F'|' '$2 == "not_applicable" {print $1}' "$DIR/classification.txt" || true)
job_of() { grep -vE '^[[:space:]]*(#|$)' "$MANIFEST" | awk -F'|' -v n="$1" '$1 == n {print $2}'; }
# The classifier discipline whose verdict may stand a row's job down. The
# physical topology has a verdict of its own; any other job
# `<discipline>-<part>` (database-lifecycle) is one part of that discipline's
# work and follows its verdict.
discipline_of() {
  local j; j=$(job_of "$1")
  case "$j" in
    database-topology) echo topology ;;
    *) printf '%s\n' "${j%%-*}" ;;
  esac
}
# True when the classifier stood down the discipline of row $1's job. A row
# the manifest does not know has no discipline and is never stood down.
stood_down_row() {
  local d; d=$(discipline_of "$1")
  [ -n "$d" ] && grep -qxF "$d" <<<"$stood_down"
}

{
  echo '## DESKILO QUALITY REPORT'
  echo
  echo '| Discipline | | Evidence |'
  echo '|---|---|---|'
  while IFS='|' read -r name outcome detail; do
    case "$outcome" in
      success) mark='✅ PASS' ;;
      skipped)
        if grep -qxF "$name" <<<"$conditional"; then
          mark='⏭️ SKIPPED (waits on an earlier row)'
        else
          mark='❌ FAIL (did not run)'
        fi ;;
      not_measured)
        if not_measured_ok "$name"; then
          mark='➖ NOT MEASURED (train run without coverage)'
        else
          mark='❌ FAIL (not measured on a run that keeps coverage)'
        fi ;;
      not_in_scope)
        if not_in_scope_ok "$name"; then
          mark="➖ NOT IN SCOPE (queue run scoped to: ${QUALITY_SCOPE})"
        else
          mark='❌ FAIL (claims not in scope, but a shard of its tests is in the computed scope or the plan ran it)'
        fi ;;
      not_applicable)
        if stood_down_row "$name"; then
          mark='➖ NOT APPLICABLE (classifier)'
        else
          mark='❌ FAIL (claims not applicable without the classifier)'
        fi ;;
      *)       mark='❌ FAIL' ;;
    esac
    printf '| %s | %s | %s |\n' "$name" "$mark" "$detail"
  done <<<"$rows"
  # #3663 -- a job a re-run did not run again has its rows only under an
  # earlier attempt: the table says which attempt each input came from.
  if [ -s "$DIR/attempts.txt" ]; then
    echo
    echo 'Rows read from an earlier attempt of this run (that job was not re-run):'
    while IFS='|' read -r input artifact; do
      printf -- '- %s: `%s`\n' "$input" "$artifact"
    done < "$DIR/attempts.txt"
  fi
  # #3735 -- a re-run of one failed shard keeps the others' results of an
  # earlier attempt: the table says which attempt each shard's result came from.
  if [ -s "$DIR/shard-attempts.txt" ]; then
    echo
    echo 'Test shards, by the attempt their result came from:'
    while IFS='|' read -r shard attempt; do
      if [ -z "$attempt" ]; then
        printf -- '- %s: no attempt of this run produced it\n' "$shard"
      elif [ "$attempt" = "${GITHUB_RUN_ATTEMPT:-$attempt}" ]; then
        printf -- '- %s: attempt %s\n' "$shard" "$attempt"
      else
        printf -- '- %s: attempt %s (earlier; not re-run)\n' "$shard" "$attempt"
      fi
    done < "$DIR/shard-attempts.txt"
  fi
  echo
  echo '> Performance is not a row here, and the guards that exist prove'
  echo '> different things: a draw-call budget is algorithmic, a query'
  echo '> budget is a clock against a real planner, the 12-second Android'
  echo '> boot is an EMULATOR deadlock alarm, and the nightly journey'
  echo '> benchmark counts round trips and frames. None of them is a'
  echo '> millisecond measured on a device — see docs/domain/PERFORMANCE.md.'
} | tee "$OUT"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  cat "$OUT" >> "$GITHUB_STEP_SUMMARY"
fi

# Completeness: every expected row, exactly once, and nothing unexpected.
names=$(printf '%s\n' "$rows" | cut -d'|' -f1)
while read -r want; do
  [ -z "$want" ] && continue
  n=$(grep -cxF "$want" <<<"$names")
  if [ "$n" -eq 0 ]; then
    echo "::error::the report has no row for '$want' — its job died, its step was renamed, or its artifact was lost"
    status=1
  elif [ "$n" -gt 1 ]; then
    echo "::error::the report has $n rows for '$want'"
    status=1
  fi
done <<< "$expected"
while read -r have; do
  [ -z "$have" ] && continue
  if ! grep -qxF "$have" <<<"$expected"; then
    echo "::error::row '$have' is not in $MANIFEST — add it there, so the gate knows to wait for it"
    status=1
  fi
done <<< "$names"

# Outcomes: success, or skipped where the manifest allows it.
while IFS='|' read -r name outcome detail; do
  case "$outcome" in
    success) ;;
    skipped)
      if ! grep -qxF "$name" <<<"$conditional"; then
        echo "::error::'$name' did not run and is not conditional"
        status=1
      fi ;;
    not_measured)
      if ! not_measured_ok "$name"; then
        echo "::error::'$name' was not measured, but this run keeps coverage"
        status=1
      fi ;;
    not_in_scope)
      if ! not_in_scope_ok "$name"; then
        echo "::error::'$name' claims not in scope, but the computed scope (${QUALITY_SCOPE:-full}) and the plan do not leave out every shard its tests run in"
        status=1
      fi ;;
    not_applicable)
      if ! stood_down_row "$name"; then
        echo "::error::'$name' claims not applicable, but the classifier did not stand its job down"
        status=1
      fi ;;
    *)
      echo "::error::'$name' regressed"
      status=1 ;;
  esac
done <<< "$rows"

if [ "$status" -ne 0 ]; then
  echo "::error::the report is red — the table above says which discipline, or which row is missing"
fi
exit "$status"
