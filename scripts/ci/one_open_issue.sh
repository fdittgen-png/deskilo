#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# One open issue per problem. A check that opens a new issue for every run is a check nobody reads after a few days.
#
#   scripts/ci/one_open_issue.sh TITLE BODY_FILE [TITLE_END]
#
# Comments on the oldest open issue whose title ends with TITLE_END (the whole TITLE when it is not given), or opens one
# named TITLE. The titles are listed and compared here: GitHub's title search matches words, not the title, and a new
# issue reaches it late.
set -euo pipefail
title=${1:?usage: one_open_issue.sh TITLE BODY_FILE [TITLE_END]}
body=${2:?usage: one_open_issue.sh TITLE BODY_FILE [TITLE_END]}
end=${3:-$title}
repo=${GITHUB_REPOSITORY:-fdittgen-png/deskilo}
GH="${GH:-gh}"

# an answer that could not be read ends the script here: guessing "none" would open the duplicate this file prevents
open=$("$GH" issue list --repo "$repo" --state open --limit 2000 --json number,title)
number=$(jq -r --arg end "$end" '[.[] | select(.title | endswith($end)) | .number] | min // empty' <<< "$open")
if [ -n "$number" ]; then
  "$GH" issue comment "$number" --repo "$repo" --body-file "$body"
else
  "$GH" issue create --repo "$repo" --title "$title" --body-file "$body"
fi
