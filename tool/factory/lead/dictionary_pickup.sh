#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# dictionary_pickup.sh BRANCH — puts the refreshed data dictionary on the integration branch BRANCH, checked out here.
# `CI · Dictionary refresh` pushes the regenerated files to `ci/dictionary-refresh`; Actions may not open a pull request
# here, so the next batch carries them. after_merge.sh runs this once the next integration branch is ready.
#   - Only the generated files are taken: the refresh starts from an older master than BRANCH.
#   - The schema marker only rises: an older refresh never replaces a newer dictionary.
#   - A batch that holds nothing yet is left alone: the dictionary by itself is not worth a batch.
# The dictionary is documentation: a failure is reported and exits 1, and the caller carries on.
set -u
B=${1:?integration branch}
FROM=origin/ci/dictionary-refresh
FILES="docs/database/columns.csv docs/database/dictionary.html docs/database/dictionary.json docs/database/relationships.csv"
marker() { git show "$1:docs/database/dictionary.json" 2>/dev/null | sed -n 's/.*"schemaMarker": \([0-9]*\).*/\1/p' | head -1; }
[ "$(git symbolic-ref -q --short HEAD)" = "$B" ] || { echo "dictionary: $B is not checked out"; exit 1; }
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "dictionary: uncommitted changes"; exit 1; }
new=$(marker "$FROM"); old=$(marker HEAD)
[ -n "$new" ] || { echo "dictionary: no refresh waiting"; exit 0; }
[ -n "$old" ] || { echo "dictionary: $B has no schema marker"; exit 1; }
[ "$new" -gt "$old" ] || { echo "dictionary: already at $old"; exit 0; }
if git diff --quiet origin/master HEAD; then echo "dictionary: $B is empty, $new waits for the next batch"; exit 0; fi
start=$(git rev-parse HEAD)
# shellcheck disable=SC2086 # FILES is a list of fixed paths
if git checkout -q "$FROM" -- $FILES \
  && git commit -qm "docs(database): refresh dictionary (schema marker $new)" -m "Refs #5491" \
  && git push -q origin "HEAD:refs/heads/$B"; then
  echo "dictionary refreshed from $old to $new"
else
  git reset -q --hard "$start"
  echo "DICTIONARY NOT REFRESHED: $old stays, $new is on ci/dictionary-refresh"; exit 1
fi
