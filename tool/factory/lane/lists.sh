#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# lists.sh: the five tests that ask for each new page, provider, write or nightly job by name. rules.py does not run them,
# so a missing name showed only in the preview, about 40 minutes later (six times until 29 Dec 2026).
# Run it from the worktree on committed work, before check.sh. It looks at the difference to the batch branch and ends at
# once when nothing in it can be on a list. Exit: as tests.sh (0 green, 1 red, 99 no verdict), 2 wrong use.
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"
set -u
[[ -f pubspec.yaml && -d test/app ]] || { echo "lists: run it from a DesKilo worktree" >&2; exit 2; }
int=$(git for-each-ref --sort=-version:refname --format='%(refname)' 'refs/remotes/origin/int/v3-r*' | head -1)
base=$(git merge-base HEAD "${int:-origin/master}") || exit 2
if ! git diff --name-only "$base" HEAD | grep -qE '^(supabase/migrations/|lib/app/|lib/core/navigation/|lib/.*/providers/|lib/.*_providers?\.dart|lib/.*/data/)'; then
  echo "lists: nothing in this change can be on a list"; exit 0
fi
files=()
for f in test/app/feature_off_table_test.dart test/ux/desk_guard_pages_test.dart test/app/business_switch_test.dart \
         test/app/attention/attention_writes_test.dart test/core/instance/installation_job_words_test.dart; do
  if [[ -f $f ]]; then files+=("$f"); else echo "lists: $f is gone, tell the Coordinator"; fi
done
exec bash "$HOME/.claude/lane-tools/tests.sh" "${files[@]}"
