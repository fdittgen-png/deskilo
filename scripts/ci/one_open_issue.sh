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
#
# It writes nothing when the issue's body or its latest comment already says the same, the line with the link to the run
# aside: every comment is a mail to the owner, and one without news teaches them to skip the next.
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
  # an issue that could not be read counts as "not said yet": a repeated comment is better than a lost report
  said=$("$GH" issue view "$number" --repo "$repo" --json body,comments |
    jq --rawfile new "$body" '
      def text: gsub("\r"; "") | split("\n") | map(select(contains("/actions/runs/") | not)) | join("\n") | sub("\\s+$"; "");
      ($new | text) as $now | [.body, (.comments | last | .body // "")] | any(text == $now)') || said=false
  if [ "$said" = true ]; then
    echo "issue #$number already says this; nothing written"
    exit 0
  fi
  "$GH" issue comment "$number" --repo "$repo" --body-file "$body"
else
  "$GH" issue create --repo "$repo" --title "$title" --body-file "$body"
fi
