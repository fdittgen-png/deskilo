#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# check.sh [extra test files or folders...]: what a lint preview in CI would say about this branch, on this Mac in about five
# minutes, everything in one go. Run it from the worktree with the work committed; give the command 10 minutes.
#   1 the generated files and the code health (regen.sh)    2 no attribution line, no secret, no silent undo of the base
#   3 the analyzer over the whole project                   4 test/lint, test/i18n, the changed tests, the tests that import
#     or name a changed tool, lane_map.txt's picks and the extras, bundled (tests.sh)     5 the suites of touched packages
#   6 with SQL: every changed file parses, and snapshots, digests and migrations agree (sql_check.sh)
# 3 to 5 always run to their end, so every red is in one answer. "CHECK GREEN <sha>" is the READY evidence of an item that
# gets a merge run of its own (a migration, or WIDE): it needs no lint preview. An item that merges without a merge run
# still needs preview.sh. Not covered: build_runner output (the codegen gate of the merge run checks it).
# Exit: 0 green; 1 red; 2 wrong use; 4 generated files were rebuilt: commit them and run it again.
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
set -u
T=$HOME/.claude/lane-tools
[[ -f tool/preflight.dart ]] || { echo "check: run it from a DesKilo worktree" >&2; exit 2; }
[[ -z "$(git status --porcelain -uno)" ]] || { echo "check: commit your work first (the answer belongs to one sha)" >&2; exit 2; }
int=origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)
git fetch -q origin "${int#origin/}" 2>/dev/null
mb=$(git merge-base HEAD "$int") || { echo "check: no merge base with $int" >&2; exit 2; }
sha=$(git rev-parse HEAD); start=$SECONDS; red=()
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
git diff --name-only --diff-filter=AMR "$mb" HEAD > "$work/changed"

bash "$T/regen.sh" "$mb" || { [[ $? == 1 ]] && exit 4; exit 1; }

BASE=$mb HEAD=$sha bash scripts/tool_lines_check.sh > "$work/lines" 2>&1 || { red+=("attribution line in a commit message"); head -8 "$work/lines"; }
if gl=$(command -v gitleaks); then
  GITLEAKS_BIN=$gl bash scripts/secret_scan.sh "$mb" "$sha" > "$work/secrets" 2>&1 || { red+=("secret scan"); grep -vE '^[[:space:]]*$' "$work/secrets" | tail -12; }
fi
dart run tool/stale_base_guard.dart --head "$sha" --base "$int" --title "check" > "$work/stale" 2>&1 || { red+=("stale base: a recent change of $int is undone"); tail -12 "$work/stale"; }

if grep -qE '^supabase/(migrations|tests/database|schema)/|^assets/instance/contract' "$work/changed"; then
  bash "$T/sql_check.sh" "$int" > "$work/sql" 2>&1 && ! grep -q 'NOT READY YET' "$work/sql" || { red+=("sql"); tail -12 "$work/sql"; }
fi

# The analyzer has a slot of its own on this Mac, the tests have theirs: side by side they cost no more than one of them.
( bash "$T/analyze.sh" > "$work/analyze" 2>&1; echo $? > "$work/analyze.exit" ) &
picks=$( { grep -E '^test/.*_test\.dart$' "$work/changed" | grep -vE '^test/(lint|i18n|browser|topology)/'
           python3 "$T/tool_picks.py" "$work/changed"
           python3 "$T/lane_map_picks.py" "$T/lane_map.txt" "$work/changed"
           printf '%s\n' "$@"; } | awk 'NF' | sort -u | while read -r p; do [[ -e "$p" ]] && echo "$p"; done)
# A migration handed in behind others not on int yet leaves a gap in the numbers, which this one test counts as an error.
grep -q '^supabase/migrations/' "$work/changed" && picks=$(grep -v '^test/tool/project_scale_test.dart$' <<< "$picks")
# shellcheck disable=SC2086 # one word per path
bash "$T/tests.sh" test/lint test/i18n $picks > "$work/tests" 2>&1 || red+=("tests")
tail -60 "$work/tests"
wait
[[ "$(cat "$work/analyze.exit" 2>/dev/null)" == 0 ]] || { red+=("analyze"); tail -20 "$work/analyze"; }

for pk in $(sed -nE 's#^packages/([^/]+)/.*#\1#p' "$work/changed" | sort -u); do
  [[ -d "packages/$pk/test" ]] || continue
  if [[ "$pk" == deskilo_push ]]; then suite="$HOME/.claude/hooks/guarded-flutter-test.sh"; else suite="dart test"; fi
  (cd "packages/$pk" && dart pub get && dart analyze --fatal-infos && $suite) > "$work/pk" 2>&1 || { red+=("package $pk"); tail -20 "$work/pk"; }
done

took="$((SECONDS - start)) s"
if [[ ${#red[@]} -gt 0 ]]; then
  printf 'CHECK RED %s after %s:' "${sha:0:10}" "$took"; printf ' [%s]' "${red[@]}"; echo; exit 1
fi
echo "CHECK GREEN ${sha:0:10} in $took (base $int)"
