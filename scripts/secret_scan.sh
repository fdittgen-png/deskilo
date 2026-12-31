#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A clean final tree does not excuse a secret introduced then removed in a PR.
#
#   scripts/secret_scan.sh [BASE HEAD]   the files, and the commits of BASE..HEAD
#   scripts/secret_scan.sh --history     the files, and every commit of master and of the open batches (weekly)
#
# #5856 -- a batch reads what is new. Batches are squashed into master and each
# stands on the head of the one before, so BASE..HEAD of a batch holds the
# commits of all earlier ones: 5,847 of them on 31 December 2026, for 27 new
# ones. What the last merged batch holds is left out when its own scan read it
# with the same rules (`earlier_batch`); anything else, and every doubt, reads
# the whole range.
set -euo pipefail
scanner=${GITLEAKS_BIN:?pinned scanner path required}
config="$(git rev-parse --show-toplevel)/.gitleaks.toml"

after=""  # the commit whose whole history is left out
why=""    # the reason, for the log: of leaving it out, or of leaving out nothing

# One question to the host, asked three times. An answer that does not come is an
# error of its own, never an empty answer.
ask() {
  local out try
  for try in 1 2 3; do
    out=$(gh api "$@" 2>/dev/null) && { printf '%s' "$out"; return 0; }
    [[ "$try" == 3 ]] || sleep "${SCAN_ASK_WAIT:-5}"
  done
  return 1
}

# Sets `after` when HEAD ($2) is a batch and all of this holds for the last batch
# that was merged: it is a merged pull request of this repository, it is part of
# HEAD, the rules of the scan are the same since, and the job `quality · secret
# scan` succeeded on exactly that commit in a run of the pull request. A run that
# was started by hand or by a push reads the files and no commits, so its green
# proves nothing here.
earlier_batch() {
  local base=$1 head=$2 repo=${GITHUB_REPOSITORY:-} found number sha squash changed runs run jobs
  local rules=(.gitleaks.toml .gitleaksignore scripts/secret_scan.sh scripts/install_gitleaks.sh)
  [[ -n "$repo" && "${SCAN_REPOSITORY:-}" == "$repo" ]] || { why="the pull request comes from another repository"; return; }
  [[ "${SCAN_BRANCH:-}" == milestone/* ]] || { why="the pull request is not a batch"; return; }
  found=$(ask "repos/$repo/pulls?state=closed&base=master&sort=updated&direction=desc&per_page=100" --jq \
    '[.[] | select(.merged_at != null and .head.repo.full_name == "'"$repo"'" and (.head.ref | startswith("milestone/")))]
      | max_by(.merged_at) | select(. != null) | "\(.number) \(.head.sha) \(.merge_commit_sha)"') \
    || { why="the host could not be asked for the last merged batch"; return; }
  read -r number sha squash <<< "$found" || true
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { why="there is no merged batch"; return; }
  [[ "$sha" != "$head" ]] || { why="the last merged batch (#$number) is this one"; return; }
  git merge-base --is-ancestor "$sha" "$head" 2>/dev/null \
    || { why="the last merged batch (#$number, ${sha:0:12}) is not part of this one"; return; }
  # The files as they lie here, because they are what scans. That batch was read
  # with master's rules of its day, so a change that master took back since counts.
  changed=$(git rev-list --full-history "$base" "^$sha" -- "${rules[@]}") \
    || { why="the changes of the rules since the last merged batch (#$number, ${sha:0:12}) could not be read"; return; }
  { git diff --quiet "$sha" -- "${rules[@]}" && [[ -z "$changed" || "$changed" == "$squash" ]]; } \
    || { why="the rules, the scanner or this script changed since the last merged batch (#$number, ${sha:0:12})"; return; }
  runs=$(ask "repos/$repo/actions/workflows/quality.yml/runs?event=pull_request&per_page=20&head_sha=$sha" --jq \
    '.workflow_runs[] | select(.event == "pull_request") | .id') \
    || { why="the host could not be asked for the runs of ${sha:0:12}"; return; }
  for run in $runs; do
    jobs=$(ask "repos/$repo/actions/runs/$run/jobs?per_page=100" --jq \
      '.jobs[] | select(.name == "quality · secret scan") | .conclusion') \
      || { why="the host could not be asked for the jobs of run $run"; return; }
    [[ "$jobs" == success ]] || continue
    after=$sha
    why="the last commit of pull request #$number, the last merged batch, whose own scan was green in run $run"
    return
  done
  why="there is no green scan of ${sha:0:12}, the last commit of the last merged batch (#$number)"
}

say() {
  echo "Secret scan: $1"
  [[ -z "${GITHUB_STEP_SUMMARY:-}" ]] || printf '### Secret scan\n\n%s\n' "$1" >> "$GITHUB_STEP_SUMMARY"
}

# Export actual source contents, including new files, without ignored build
# caches. Tracked files are scanned even if their path matches .gitignore.
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
git ls-files -z --cached --others --exclude-standard | tar -c --null -T - -f "$scratch/source.tar"
mkdir "$scratch/tree"
tar -xf "$scratch/source.tar" -C "$scratch/tree"
(cd "$scratch/tree"; "$scanner" dir . --config "$config" --redact=100 --no-banner --ignore-gitleaks-allow)

# The commits that $1 (the words of a range) names.
commits() {
  # A checkout without file contents (filter: blob:none) reads them from the
  # server one commit at a time: 8 minutes for a batch on 21 Dec 2026. Ask for
  # every content the range adds or replaces at once. A failed request costs
  # only that time: the scan below still asks for what is missing by itself.
  if [[ "$(git config --get remote.origin.promisor || true)" == true ]]; then
    # shellcheck disable=SC2086 # the words of the range are separate arguments
    git log --raw --no-abbrev --no-renames --format= $1 -- \
      | awk '{ print $3; print $4 }' | { grep -vE '^0*$' || true; } | sort -u > "$scratch/contents.txt"
    if [[ -s "$scratch/contents.txt" ]]; then
      git -c fetch.negotiationAlgorithm=noop fetch --quiet --no-tags --no-write-fetch-head \
        --recurse-submodules=no --filter=blob:none origin --stdin < "$scratch/contents.txt" \
        || echo "The range's contents could not be fetched at once; the scan reads them one by one" >&2
    fi
  fi
  # --text: .gitattributes leaves the text of generated files out of a diff, and the scan reads diffs.
  "$scanner" git . --config "$config" --redact=100 --no-banner --no-color --ignore-gitleaks-allow --log-opts="--text $1" \
    2>&1 | tee "$scratch/commits.log"
  # When git stops halfway, the scanner names the error, finds nothing in what it
  # did read and ends well. The next batch relies on this green, so it is red.
  ! grep -qE ' (ERR|FTL) ' "$scratch/commits.log" || { echo "Not every commit was read, see the error above" >&2; return 3; }
}

if [[ "${1:-}" == --history ]]; then
  refs=$(git for-each-ref --format='%(refname)' refs/remotes/origin/master refs/remotes/origin/int refs/remotes/origin/milestone)
  grep -qx refs/remotes/origin/master <<< "$refs" || { echo "The history of master is not here" >&2; exit 2; }
  refs=$(paste -sd ' ' - <<< "$refs")
  # shellcheck disable=SC2086
  say "the whole history is read, $(git rev-list --count $refs) commits: ${refs//refs\/remotes\/origin\//}."
  commits "$refs"
  exit
fi

base=${1:-}
head=${2:-}
if [[ -n "$base" || -n "$head" ]]; then
  [[ "$base" =~ ^[0-9a-f]{40}$ && "$head" =~ ^[0-9a-f]{40}$ ]] || {
    echo "The PR scan requires both exact commit SHAs" >&2; exit 2;
  }
  git cat-file -e "$base^{commit}"
  git cat-file -e "$head^{commit}"
  all=$(git rev-list --count "$base..$head")
  earlier_batch "$base" "$head"
  if [[ -n "$after" ]]; then
    say "$(git rev-list --count "$base..$head" "^$after") of $all commits are read. The scan starts after ${after:0:12}, $why."
  else
    say "the whole range is read: $why. $all commits."
  fi
  commits "$base..$head${after:+ ^$after}"
elif [[ "${GITHUB_EVENT_NAME:-}" == pull_request ]]; then
  echo "The PR range is missing; refusing an incomplete scan" >&2
  exit 2
fi
