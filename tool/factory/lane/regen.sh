#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# regen.sh [<base-ref>]: rebuilds every generated file this branch's change can make stale, in the order tool/preflight.dart
# gives, then runs the code-health check. Run it from the worktree. preview.sh calls it before it starts a run in CI.
# Why (21 Dec 2026): of 44 red previews since 19 Dec, 20 were a generated file nobody had rebuilt (recorder vocabulary 7,
# instance bundle 6, guides and help 5, dependency map 2) and 7 the code-health baseline. Each one cost a CI run, a fix and
# a second CI run; this takes about a minute.
# Exit: 0 nothing was stale; 1 files were rebuilt: review and commit them; 2 a generator failed; 3 a check refuses the tree;
# 75 or 99 no room on this Mac: no verdict, run it again.
# A provider whose body alone changed gets its new hash here (provider_hash.dart); one that needs build_runner is named.
# Left out on purpose: build_runner itself (3 GB; the codegen gate in CI checks it) and record_applied_migrations (it would
# record a migration that was never applied).
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
set -u
[[ -f tool/preflight.dart ]] || { echo "regen: run it from a DesKilo worktree" >&2; exit 2; }
# 25 Dec: the generators hold up to 819 MB for about a minute (measured over the whole tree) and asked nobody for it.
if [[ -z "${REGEN_BOOKED:-}" ]]; then REGEN_BOOKED=1 exec python3 "$(dirname "$0")/ram.py" run regen 900 -- bash "$0" "$@"; fi
base=${1:-origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)}
mb=$(git merge-base HEAD "$base") || { echo "regen: no merge base with $base" >&2; exit 2; }
start=$SECONDS
# The whole working tree as a git tree id, uncommitted and new files included; the real index is not touched.
snapshot() {
  local index; index=$(mktemp)
  cp "$(git rev-parse --git-path index)" "$index"
  GIT_INDEX_FILE=$index git add -A >/dev/null 2>&1
  GIT_INDEX_FILE=$index git write-tree
  rm -f "$index"
}
list=$(dart run tool/preflight.dart --base "$mb" --list 2>&1) || { echo "$list" | tail -5 >&2; echo "regen: tool/preflight.dart --list failed" >&2; exit 2; }
gens=$(sed -nE 's/^ +((dart run|flutter) [^()]*[^() ]) +\([^()]*\)$/\1/p' <<<"$list" | grep -vE 'build_runner|record_applied_migrations|build_feature_registry_sql')
changed=$(git diff --name-only "$mb")
# A branch whose preflight is older than version 6 does not know the recorder and the guides.
if ! grep -q recorder_vocabulary tool/preflight/preflight.dart; then
  if grep -qE '^lib/.*[.]dart$|^lib/l10n/_fragments/' <<<"$changed"; then gens+=$'\ndart run tool/recorder_vocabulary.dart'; fi
  if grep -qE '^docs/guide/.*[.]md$' <<<"$changed"; then gens=$'dart run tool/build_user_guide.dart\n'"$gens"$'\ndart run tool/build_help.dart\ndart run tool/build_guide_site.dart'
  elif grep -qE '^docs/wiki/' <<<"$changed"; then gens+=$'\ndart run tool/build_guide_site.dart'; fi
fi
gens=$(awk 'NF && !seen[$0]++' <<<"$gens")
before=$(snapshot)
log=$(mktemp)
while read -r gen; do
  [[ -n "$gen" ]] || continue
  # shellcheck disable=SC2086 -- the command comes from the project's own list
  $gen >"$log" 2>&1 </dev/null || { echo "regen: '$gen' failed:" >&2; tail -8 "$log" >&2; rm -f "$log"; exit 2; }
done <<<"$gens"
# 24 Dec: a provider whose body alone changed needs nothing but its hash anew: 93 of the 132 generated provider files that
# changed within a month differed in nothing else, and build_runner books 3 GB for it. provider_hash.dart made all 93 the same.
build=""
if grep -E '^(lib|packages)/.*[.]dart$' <<<"$changed" | grep -v '[.]g[.]dart$' | while read -r p; do [[ -e "$p" ]] && echo "$p"; done | xargs grep -lE '^@[rR]iverpod' 2>/dev/null | grep -q .; then
  dart --packages=.dart_tool/package_config.json "$(dirname "$0")/provider_hash.dart" "$mb" --write >"$log" 2>&1 </dev/null
  build=$(grep '^needs build_runner' "$log")
fi
after=$(snapshot)
status=0
if [[ "$before" != "$after" ]]; then
  status=1
  echo "regen: these generated files were stale and are rebuilt now; review and commit them:"
  git diff --stat=140 "$before" "$after" | head -30
fi
if [[ -n "$build" ]]; then
  echo "regen: these providers changed in more than their body; run: python3 ~/.claude/lane-tools/ram.py run build_runner 3000 -- dart run build_runner build"
  echo "$build" | head -20; status=3
fi
# The registry rows are printed, not written: their place is the migration that adds the feature.
if grep -q '^lib/features/workspace/domain/workspace_feature.dart$' <<<"$changed"; then
  rows=$(dart run tool/build_feature_registry_sql.dart 2>/dev/null </dev/null | sed 's/^\(Running build hooks[.]*\)*//' | awk 'NF')
  if [[ -n "$rows" ]]; then echo "regen: the migration lacks these feature registry rows:"; echo "$rows" | head -40; status=3; fi
fi
if ! dart run tool/code_health.dart --check >"$log" 2>&1 </dev/null; then
  echo "regen: code health refuses the tree (dart run tool/code_health.dart --check):"
  grep -E 'NEW|over the length|WORSE|GONE|failure|refus' "$log" | head -12; status=3
fi
rm -f "$log"
echo "regen: exit $status, $(awk 'NF' <<<"$gens" | wc -l | tr -d ' ') generator(s) and the code-health check in $((SECONDS - start)) s"
exit $status
