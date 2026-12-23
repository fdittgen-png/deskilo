#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A clean final tree does not excuse a secret introduced then removed in a PR.
set -euo pipefail
scanner=${GITLEAKS_BIN:?pinned scanner path required}
config="$(git rev-parse --show-toplevel)/.gitleaks.toml"
base=${1:-}
head=${2:-}
# Export actual source contents, including new files, without ignored build
# caches. Tracked files are scanned even if their path matches .gitignore.
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
git ls-files -z --cached --others --exclude-standard | tar -c --null -T - -f "$scratch/source.tar"
mkdir "$scratch/tree"
tar -xf "$scratch/source.tar" -C "$scratch/tree"
(cd "$scratch/tree"; "$scanner" dir . --config "$config" --redact=100 --no-banner --ignore-gitleaks-allow)
if [[ -n "$base" || -n "$head" ]]; then
  [[ "$base" =~ ^[0-9a-f]{40}$ && "$head" =~ ^[0-9a-f]{40}$ ]] || {
    echo "The PR scan requires both exact commit SHAs" >&2; exit 2;
  }
  git cat-file -e "$base^{commit}"
  git cat-file -e "$head^{commit}"
  # A checkout without file contents (filter: blob:none) reads them from the
  # server one commit at a time: 8 minutes for a batch on 21 Dec 2026. Ask for
  # every content the range adds or replaces at once. A failed request costs
  # only that time: the scan below still reads what is missing by itself.
  if [[ "$(git config --get remote.origin.promisor || true)" == true ]]; then
    git log --raw --no-abbrev --no-renames --format= "$base..$head" \
      | awk '{ print $3; print $4 }' | { grep -vE '^0*$' || true; } | sort -u > "$scratch/contents.txt"
    if [[ -s "$scratch/contents.txt" ]]; then
      git -c fetch.negotiationAlgorithm=noop fetch --quiet --no-tags --no-write-fetch-head \
        --recurse-submodules=no --filter=blob:none origin --stdin < "$scratch/contents.txt" \
        || echo "The range's contents could not be fetched at once; the scan reads them one by one" >&2
    fi
  fi
  # --text: .gitattributes leaves the text of generated files out of a diff, and the scan reads diffs.
  "$scanner" git . --config "$config" --redact=100 --no-banner --ignore-gitleaks-allow --log-opts="--text $base..$head"
elif [[ "${GITHUB_EVENT_NAME:-}" == pull_request ]]; then
  echo "The PR range is missing; refusing an incomplete scan" >&2
  exit 2
fi
