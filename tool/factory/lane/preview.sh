#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# preview.sh [<int-ref>] — lane tool: proves an item WITHOUT a migration and not WIDE in CI, in one lint-preview run. Green
# merges directly. An item with a migration, or WIDE, uses check.sh instead: its merge run repeats all of this.
#
# What runs: test/lint, test/i18n, the static gates, and the tests of the areas the branch touches. Import tracing missed
# tests that reach a changed kit widget through several screens, so the picks go by area:
#   lib/core/** or lib/app/** -> test/core and test/app         lib/features/<x>/** -> test/features/<x>
#   a screen, the app shell or a route -> the cross-cutting folders (test/ux, test/a11y, ...; listed in the workflow)
#   a changed test file -> that file        tool/** or scripts/** -> the tests that import or name the file (tool_picks.py)
#   what lane_map.txt adds, e.g. the five flag-ritual tests for a new feature flag
#   an English text that changed -> the tests that still hold its old words, wherever they stand (word_picks.py)
# A journey of the browser walk that taps or reads a word this change takes away or moves is walked beside the run, in the
# same time, against a real database (walk_picks.py; browser-walk.yml). It is part of the evidence: "BROWSER-WALK <id>".
# Before anything is dispatched: the imports a new export makes unnecessary in files the change does not touch (export_look.py).
# The source rules (270 files of test/lint and test/i18n that need no Flutter) also run here, on plain Dart beside the steps
# below, in two to three minutes and without the test slot (rules.py): red, nothing is dispatched or the run is stopped.
# Usage, in the lane's worktree, work committed:   ~/.claude/lane-tools/preview.sh       (three to four minutes; timeout 8)
# The inventory tests the change has to be entered in (first_tests.txt: a new route in the route golden, a migration in the
# upgrade fixtures) run here too, about a minute, in the small test lane.
#   PREVIEW_DRY=1 prints the picks only.   PREVIEW_NOREGEN=1 skips the generators.   PREVIEW_FORCE=1 previews any item
#   (check.sh does both when this Mac's test slot is taken).
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
set -u
T=$HOME/.claude/lane-tools
INT=${1:-origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)}
git fetch -q origin "${INT#origin/}" 2>/dev/null
git rev-parse -q --verify "$INT^{commit}" >/dev/null || { echo "preview: no such int ref $INT" >&2; exit 2; }
[ -z "$(git status --porcelain -uno)" ] || { echo "preview: commit your work first (the preview runs the pushed sha)" >&2; exit 2; }
grep -q '^      picks:' .github/workflows/lint-preview.yml 2>/dev/null \
  || { echo "preview: this branch's preview workflow is older than 22 Dec: merge $INT first (merge_int.sh), then run this again" >&2; exit 2; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mb=$(git merge-base HEAD "$INT"); git diff --name-only --diff-filter=AMR "$mb" HEAD > "$work/changed"
areas=$( {
  while read -r f; do
    case "$f" in
      (lib/core/*|lib/app/*) echo test/core; echo test/app ;;   # bash 3.2 wants the opening parenthesis in a $( )
      (lib/features/*) x=${f#lib/features/}; echo "test/features/${x%%/*}" ;;
      (test/lint/*|test/i18n/*|test/browser/*) ;;
      (test/*_test.dart) echo "$f" ;;
    esac
  done < "$work/changed"
  python3 "$T/lane_map_picks.py" "$T/lane_map.txt" "$work/changed"
  python3 "$T/tool_picks.py" "$work/changed"
  python3 "$T/word_picks.py" "$work/changed" "$mb" | tee "$work/words"
} | awk 'NF' | sort -u | while read -r p; do [ -e "$p" ] && echo "$p"; done)
cross=false; also=""
if git diff --name-only "$mb" HEAD | grep -qE '^(lib/.+/presentation/|lib/app/|lib/core/ui/|lib/.*route[^/]*[.]dart$)'; then
  cross=true; also="test/a11y test/app test/tool test/features/task_recorder test/ux test/desktop
    test/core/ui test/core/demo test/core/navigation test/core/theme"
fi
# A migration handed in behind others leaves a gap in the numbers until those merge, and one test counts that as an error.
if grep -q '^supabase/migrations/' "$work/changed"; then
  areas=$(for p in $areas $also; do
    if [ -e "$p/project_scale_test.dart" ]; then find "$p" -name '*_test.dart'; else echo "$p"; fi
  done | grep -v '^test/tool/project_scale_test.dart$' | sort -u); cross=false; also=""
fi
count() { # test files under the given paths, each once
  local p; for p in "$@"; do if [ -d "$p" ]; then find "$p" -name '*_test.dart'; else echo "$p"; fi; done | sort -u | awk 'NF' | wc -l | tr -d ' '
}
# shellcheck disable=SC2086 # one word per path
picked=$(count $areas); total=$(count test/lint test/i18n $areas $also)
why=""
[ "$picked" -gt 500 ] && why="WIDE ($picked picked test files)"
grep -q '^supabase/migrations/' "$work/changed" && why="an item with a migration"
if [ -n "$why" ] && [ "${PREVIEW_FORCE:-0}" != 1 ]; then
  echo "preview: $why gets a merge run, which repeats every test and gate: nothing to preview."
  echo "  READY evidence: bash $T/check.sh (\"CHECK GREEN <sha>\")$(grep -q '^supabase/' "$work/changed" && echo ' and the green db-preview')."; exit 5
fi
# About 170 files take a runner as long as the gates take theirs, so the answer waits for neither.
parts=$(( (total + 169) / 170 )); [ "$parts" -gt 6 ] && parts=6; [ "$parts" -lt 1 ] && parts=1
echo "preview: test/lint, test/i18n and $picked test file(s) from: $(echo $areas)$([ $cross = true ] && echo '; the cross-cutting folders')"
echo "preview: about $total test files on $parts runner(s), and the static gates"
[ "${PREVIEW_DRY:-0}" = 1 ] && exit 0
# 22 Dec: 41 of the last 45 red previews were red by such a rule or the analyzer, told after 10 to 20 minutes in CI.
RULES_CHANGED=$work/changed python3 "$T/rules.py" > "$work/rules" 2>&1 & rules=$!
first=""
trap 'kill $rules $first $([ -n "$first" ] && pgrep -P "$first") 2>/dev/null; wait $rules $first 2>/dev/null; rm -rf "$work"' EXIT
rules_exit=""; noroom=0
rules_red() { # waits for the source rules and the inventory tests and says what they found; a second call repeats the answer
  local x n; [ -n "$rules_exit" ] || { wait $rules; rules_exit=$?; }; x=$rules_exit
  if [ $x = 1 ]; then cat "$work/rules"; else grep '^rules:' "$work/rules" | tail -2; fi
  if [ -n "$first" ]; then
    # Red is exit 1 only: a run the memory guard stopped, or one that is still waiting for the lane, is left to CI.
    for n in $(seq 1 84); do kill -0 "$first" 2>/dev/null || break; sleep 5; done
    if kill -0 "$first" 2>/dev/null; then echo "preview: the inventory tests found no room on this Mac; CI runs them"; noroom=1
    else
      wait "$first"; n=$?; first=""
      if [ $n = 1 ]; then x=1; grep -v '^tests: exit' "$work/first"; else echo "preview: inventory tests: $(tail -1 "$work/first" | cut -c1-60)"; fi
      [ $n -gt 1 ] && noroom=1
    fi
  fi
  [ $x = 1 ]
}
# 27 of the 44 red previews of 19 to 21 December were a generated file nobody had rebuilt, or the code-health baseline.
if [ "${PREVIEW_NOREGEN:-0}" != 1 ]; then
  bash "$T/regen.sh" "$mb"; g=$?
  case $g in (0) ;; (75|99) echo "preview: no room for the generators on this Mac: no verdict, nothing dispatched; run this again" >&2; exit 75 ;;
    (*) echo "preview: nothing dispatched; commit what regen.sh rebuilt (or fix what it names), then run this again" >&2; exit 4 ;; esac
fi
sha=$(git rev-parse HEAD)
if ! tl=$(BASE=$mb HEAD=$sha bash scripts/tool_lines_check.sh 2>&1); then
  echo "preview: an attribution line in a commit message; nothing dispatched:" >&2; echo "$tl" | head -8 >&2; exit 3
fi
# 23 Dec: two previews were red by an import that a new export in another file had made unnecessary; whoever works here
# analyses the changed files only. A second, by the analyzer's own rule; 90 green merges gave no false alarm.
if ! ex=$(python3 "$T/export_look.py" "$mb" "$sha" 2>/dev/null) && [ -n "$ex" ]; then
  echo "preview: the analyzer will refuse these imports; nothing dispatched. Remove them, commit, run this again:" >&2; echo "$ex" | head -30 >&2; exit 1
fi
# The rule of the server functions' own workflow, which no merge run starts: a catch says what happened.
if grep -q '^supabase/functions/' "$work/changed" && command -v deno > /dev/null; then
  deno run -A supabase/functions/_shared/catch_check.ts > "$work/catch" 2>&1 \
    || { tail -12 "$work/catch" >&2; echo "preview: red by a catch of a server function that says nothing; nothing dispatched" >&2; exit 1; }
fi
if gl=$(command -v gitleaks); then
  # 22 Dec: the item's own commits only (0.1 s). The scan of the whole tree took 37 s and four cores before every check, for
  # files int has had scanned already; CI still scans the whole tree of every item.
  "$gl" git . --config .gitleaks.toml --redact=100 --no-banner --ignore-gitleaks-allow --log-opts="--text --remerge-diff $mb..$sha" > "$work/secrets" 2>&1 \
    || { echo "preview: the secret scan found something; nothing dispatched:" >&2; grep -vE '^[[:space:]]*$' "$work/secrets" | tail -15 >&2; exit 3; }
fi
# After regen.sh: the test tool leaves a folder in the worktree while it runs, which regen.sh would count as a change.
# A provider changed without a build_runner run has a stale hash, which neither regen.sh nor the source rules see (#5430).
lists=$( { while read -r f; do case "$f" in (lib/*.dart) grep -q '^@[rR]iverpod' "$f" 2>/dev/null && { echo test/lint/riverpod_hash_test.dart; break; } ;; esac; done < "$work/changed"
  python3 "$T/lane_map_picks.py" "$T/first_tests.txt" "$work/changed"; cat "$work/words"; } | while read -r p; do [ -e "$p" ] && echo "$p"; done | awk '!seen[$0]++')
# 26 Dec: all of them, five at a time (what the small test lane takes). Until today the sixth and every later list was left
# out without a word, and two items of one morning lost a whole run in CI to one of those.
more=$(wc -l <<< "$lists"); [ "$more" -gt 20 ] && { echo "preview: $((more - 20)) further test file(s) of the first tests run in CI only"; lists=$(head -20 <<< "$lists"); }
if [ -n "$lists" ]; then
  ( worst=0
    xargs -n5 <<< "$lists" > "$work/fives"
    while read -r five <&3; do
      # shellcheck disable=SC2086 # one word per path
      bash "$T/tests.sh" $five; n=$?
      [ $n = 1 ] && worst=1
      [ $n -gt 1 ] && { [ $worst = 0 ] && worst=$n; break; }   # no room on this Mac: the rest is left to CI
    done 3< "$work/fives"
    exit $worst ) > "$work/first" 2>&1 & first=$!
fi
if [ -z "$first" ] && ! kill -0 $rules 2>/dev/null && rules_red; then
  echo "preview: red by a source rule; nothing dispatched. Fix them all, commit, run this again" >&2; exit 1
fi
# 23 Dec: a second run after a green one of the same branch found nothing in 26 of 26 cases of two days, at 43 machine
# minutes each, and the merge run tests the result anyway. What little came since is proved here: the source rules and the
# inventory tests above, the analyzer over the files of the branch, the test files changed since. Without a verdict for one
# of them CI is asked as before. PREVIEW_AGAIN=1 asks CI in any case.
if [ "${PREVIEW_AGAIN:-0}" != 1 ] && since=$(python3 "$T/since_green.py" "$INT" "$sha" "$(git branch --show-current)" "$work/since" 2>/dev/null); then
  read -r green at own <<< "$since"; proved=1
  echo "preview: run $green was green for $at; $own file(s) written by hand since then are proved here"
  dart=$(grep '[.]dart$' "$work/changed" | while read -r p; do [ -e "$p" ] && echo "$p"; done)
  # shellcheck disable=SC2086 # one word per path
  if [ -n "$dart" ]; then
    bash "$T/analyze.sh" $dart > "$work/analyze" 2>&1; x=$?
    case $x in (0) ;; (75|99) proved=0 ;; (*) echo "preview: red by the analyzer; nothing dispatched:" >&2; grep -vE '^analyze.sh' "$work/analyze" | head -30 >&2; exit 1 ;; esac
  fi
  if rules_red; then echo "preview: red here; nothing dispatched. Fix them all, commit, run this again" >&2; exit 1; fi
  if [ $proved = 1 ] && [ -s "$work/since/tests" ]; then
    # shellcheck disable=SC2046 # one word per path
    bash "$T/tests.sh" $(cat "$work/since/tests") > "$work/again" 2>&1; x=$?
    case $x in (0) ;; (75|99) proved=0 ;; (*) echo "preview: red by a changed test; nothing dispatched:" >&2; tail -40 "$work/again" >&2; exit 1 ;; esac
  fi
  if [ $proved = 1 ] && [ $noroom = 0 ]; then
    echo "LINT-PREVIEW $green  (sha $at)  https://github.com/fdittgen-png/deskilo/actions/runs/$green"
    echo "PROVED HERE ${sha:0:10}: $own file(s) since that green run. READY evidence as it stands; the item needs its merge run."
    exit 0
  fi
  echo "preview: no verdict here for lack of memory, so CI runs it"
fi
br="lane/pv-$(git branch --show-current 2>/dev/null | tr '/' '-' | cut -c1-40)-${sha:0:7}"
git push -q -f origin "HEAD:refs/heads/$br" || { echo "preview: push to $br failed" >&2; exit 2; }
# 27 Dec: GitHub refuses an input of over 65,535 characters, which an app-wide item reaches with 2,400 names (HTTP 422). Then
# folders go instead of the files in them: everything picked still runs. Files of test/tool stay names (one is left out above).
picks=$(echo $areas)
for depth in 3 2; do
  [ ${#picks} -gt 60000 ] || break
  picks=$(tr ' ' '\n' <<< "$picks" | awk -F/ -v d=$depth '/^test\/tool\// || NF <= d {print; next} {p=$1; for (i=2; i<=d; i++) p=p "/" $i; print p}' | sort -u | tr '\n' ' ')
done
gh workflow run lint-preview.yml --ref "$br" -f picks="$picks" -f parts="$parts" -f crosscut="$cross" >/dev/null \
  || { echo "preview: the dispatch failed" >&2; exit 2; }
# 24 Dec: one item stopped four journeys, and only the walk of the batch said so, hours after the merge.
walk=$(python3 "$T/walk_picks.py" "$mb" "$sha" 2>/dev/null | cut -f1 | tr '\n' ' '); walk=${walk% }; walked=""
if [ -n "$walk" ]; then
  # the walk itself refuses to start while Paris and the server have different days
  case "$(TZ=Europe/Paris date +%H)" in
    (23|00) walked="JOURNEYS NOT WALKED ($walk): the walk does not start between 23:00 and 01:00 in Paris. Say so in the READY note." ;;
    (*) gh workflow run browser-walk.yml --ref "$br" -f journeys="$walk" >/dev/null || walked="JOURNEYS NOT WALKED ($walk): the dispatch failed" ;;
  esac
fi
sleep 10   # one call for the id, after GitHub has registered the run; no polling
id=$(gh run list --workflow lint-preview.yml --branch "$br" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null)
if [ -n "$walk" ] && [ -z "$walked" ]; then
  wid=$(gh run list --workflow browser-walk.yml --branch "$br" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null)
  walked="BROWSER-WALK ${wid:-?}  ($walk)  https://github.com/fdittgen-png/deskilo/actions/runs/${wid:-}  (about 16 minutes, part of the evidence)"
fi
if rules_red; then
  for r in "$id" "${wid:-}"; do [ -n "$r" ] && gh run cancel "$r" >/dev/null 2>&1; done; git push -q origin --delete "$br" 2>/dev/null
  echo "preview: red here; run ${id:-?} was stopped. Fix them all, commit, run this again" >&2; exit 1
fi
echo "LINT-PREVIEW ${id:-?}  (sha ${sha:0:10})  https://github.com/fdittgen-png/deskilo/actions/runs/${id:-}"
[ -n "$walked" ] && echo "$walked"
echo "READY evidence once it is green (about 5 minutes; look at most once per 5 minutes). Red: python3 $T/red.py ${id:-<id>}"
echo "  lists every failing test and gate; fix them all before the next run. Afterwards: git push origin --delete $br"
