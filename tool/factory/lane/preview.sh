#!/usr/bin/env bash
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
# Usage, in the lane's worktree, work committed:   ~/.claude/lane-tools/preview.sh        (one to three minutes; timeout 5)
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
# 27 of the 44 red previews of 19 to 21 December were a generated file nobody had rebuilt, or the code-health baseline.
if [ "${PREVIEW_NOREGEN:-0}" != 1 ]; then
  bash "$T/regen.sh" "$mb" || { echo "preview: nothing dispatched; commit what regen.sh rebuilt (or fix what it names), then run this again" >&2; exit 4; }
fi
sha=$(git rev-parse HEAD)
if ! tl=$(BASE=$mb HEAD=$sha bash scripts/tool_lines_check.sh 2>&1); then
  echo "preview: an attribution line in a commit message; nothing dispatched:" >&2; echo "$tl" | head -8 >&2; exit 3
fi
if gl=$(command -v gitleaks); then
  GITLEAKS_BIN=$gl bash scripts/secret_scan.sh "$mb" "$sha" > "$work/secrets" 2>&1 \
    || { echo "preview: the secret scan found something; nothing dispatched:" >&2; grep -vE '^[[:space:]]*$' "$work/secrets" | tail -15 >&2; exit 3; }
fi
br="lane/pv-$(git branch --show-current 2>/dev/null | tr '/' '-' | cut -c1-40)-${sha:0:7}"
git push -q -f origin "HEAD:refs/heads/$br" || { echo "preview: push to $br failed" >&2; exit 2; }
gh workflow run lint-preview.yml --ref "$br" -f picks="$(echo $areas)" -f parts="$parts" -f crosscut="$cross" >/dev/null \
  || { echo "preview: the dispatch failed" >&2; exit 2; }
sleep 10   # one call for the id, after GitHub has registered the run; no polling
id=$(gh run list --workflow lint-preview.yml --branch "$br" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null)
echo "LINT-PREVIEW ${id:-?}  (sha ${sha:0:10})  https://github.com/fdittgen-png/deskilo/actions/runs/${id:-}"
echo "READY evidence once it is green (about 5 minutes; look at most once per 5 minutes). A red run names every test and gate"
echo "  to fix in the summary at the end of its jobs. Afterwards: git push origin --delete $br"
