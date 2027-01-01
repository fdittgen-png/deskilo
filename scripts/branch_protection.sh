#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The rules for master, as data.
#
# The rules live in docs/ci/master-ruleset.json: a file that is reviewed in
# a pull request, not a console nobody can diff. It is the body GitHub's
# ruleset API takes, and the only list of the required checks. This script
# compares it with what GitHub enforces and, for the repository owner,
# applies it.
#
#   scripts/branch_protection.sh verify         # compare; exit 1 on drift
#   scripts/branch_protection.sh show           # print the rules in force
#   scripts/branch_protection.sh apply-ruleset  # create or update the ruleset
#
# `verify` writes nothing and needs no special token: the rules in force on
# a branch can be read by anyone who can read the repository. The daily
# instance doctor runs it. `apply-ruleset` changes the repository and is a
# deliberate act of its owner.
#
# THREE OUTCOMES, never two (#1446): every command ends on one `result=`
# line. verified-match (0); verified-drift (1, a branch without any rule
# included); unverified-access (2: 403, no answer, or an answer that is not
# a list of rules). Only the first proves that the rules are in force.
#
# What the file demands, and why:
#   - The three required checks are job names, character for character. A
#     name no job reports blocks every pull request for good; `verify` and
#     test/lint/required_contexts_test.dart compare them with the workflows.
#     quality.yml has no path filter, so all three report on every pull
#     request, one that needs no database work included.
#   - Not required, because they do not report on every pull request or
#     depend on foreign infrastructure: android-boot, the platform builds
#     (web, windows-msi, macos-app) and the store uploads.
#   - Strict mode ("branches must be up to date") is on (owner, 1 January
#     2027): two pull requests can each be green and break master together,
#     so the checks that count ran with the newest master in the branch. The
#     price is one more run for every other pull request after each merge.
#   - No approval is asked for: the author of a pull request cannot approve
#     it, so the rule would stop every batch.
#   - The repository administrator may bypass the rules. Who may bypass is
#     visible to an administrator only, so `verify` cannot compare it.

set -euo pipefail

REPO="${REPO:-fdittgen-png/deskilo}"
BRANCH="${BRANCH:-master}"
# The API client, as a seam: the tests drive this real script with a stub
# and touch no setting.
GH="${GH:-gh}"
RULESET="${RULESET:-$(dirname "${BASH_SOURCE[0]}")/../docs/ci/master-ruleset.json}"

usage() {
  cat <<'EOF'
The rules for master, as data (docs/ci/master-ruleset.json).

  scripts/branch_protection.sh verify         # compare; exit 1 on drift
  scripts/branch_protection.sh show           # print the rules in force
  scripts/branch_protection.sh apply-ruleset  # create or update the ruleset

verify and show only read. apply-ruleset changes the repository and is for
its owner. Exit: 0 verified-match, 1 verified-drift, 2 unverified-access
(403, no answer, or an answer that is not a list), 64 usage.
REPO/BRANCH/GH/RULESET override the defaults.
EOF
  exit 64
}

# The one line every command ends on, and the exit status that says the same.
outcome() {
  local result="$1"; shift
  echo "branch_protection: result=${result} — $*"
  [ -z "${GITHUB_OUTPUT:-}" ] || echo "result=${result}" >> "$GITHUB_OUTPUT"
  [ -z "${GITHUB_STEP_SUMMARY:-}" ] ||
    echo "\`${REPO}@${BRANCH}\`: **${result}** — $*" >> "$GITHUB_STEP_SUMMARY"
  case "$result" in
    verified-match) return 0 ;;
    verified-drift) return 1 ;;
    *) return 2 ;;
  esac
}

# Reads a list from the API into BODY. Anything but a JSON list was not a
# read: an error page taken for "no rules" would be a verdict about settings
# nobody looked at.
BODY='' DETAIL=''
read_list() {
  local answer rc=0
  BODY='' DETAIL=''
  answer=$("$GH" api "$1" 2>&1) || rc=$?
  if [ "$rc" -eq 0 ] && jq -e 'type == "array"' <<< "$answer" > /dev/null 2>&1; then
    BODY="$answer"
    return 0
  fi
  DETAIL=$(tr '\n' ' ' <<< "$answer" | cut -c1-200)
  [ "$rc" -ne 0 ] || DETAIL="the API answered, but not with a list: $DETAIL"
  return 1
}

read_rules() { read_list "repos/${REPO}/rules/branches/${BRANCH}?per_page=100"; }

# One line per point in which the rules in force fall short of the file. A
# live rule or check the file does not name is no drift: somebody added it on
# purpose, and calling it drift invites its removal.
differences() {
  jq -r --argjson live "$BODY" '
    .rules[] as $want
    | [$live[] | select(.type == $want.type)] as $have
    | if ($have | length) == 0 then
        "rule not enforced: \($want.type)",
        ($want.parameters.required_status_checks[]?
          | "required check MISSING: \(.context)")
      else
        ($want.parameters // {}) | to_entries[] as $p
        | [$have[].parameters[$p.key]] as $values
        | if $p.key == "required_status_checks" then
            $p.value[].context as $c
            | select(any($values[][]?; .context == $c) | not)
            | "required check MISSING: \($c)"
          elif $p.key == "strict_required_status_checks_policy" then
            select(any($values[]; . == true) != $p.value)
            | "\($p.key) is not \($p.value)"
          elif ($p.value | type) == "number" then
            select(([$values[] | numbers] | max // -1) < $p.value)
            | "\($want.type): \($p.key) is below \($p.value)"
          elif $p.value == true then
            select(any($values[]; . == true) | not)
            | "\($want.type): \($p.key) is off"
          else empty end
      end' "$RULESET"
}

verify() {
  local drift context
  jq -e '.name and (.rules | length > 0)' "$RULESET" > /dev/null || {
    echo "::error::$RULESET is not a ruleset" >&2
    outcome unverified-access "there is nothing to compare with"
    return $?
  }
  read_rules || {
    echo "::warning::the rules of ${REPO}@${BRANCH} could not be read: $DETAIL" >&2
    outcome unverified-access "nothing was checked"
    return $?
  }
  drift=$(differences)
  # The rename trap: file and GitHub can agree while the job has a new name,
  # and then every pull request waits for a check that never reports.
  if [ -d .github/workflows ]; then
    while IFS= read -r context; do
      grep -rqF "name: ${context}" .github/workflows/ ||
        drift+=$'\n'"required check '${context}' matches NO job name under .github/workflows/"
    done < <(jq -r '.rules[].parameters.required_status_checks[]?.context' "$RULESET")
  fi
  if [ -z "$drift" ]; then
    outcome verified-match "every committed rule is in force"
    return $?
  fi
  while IFS= read -r line; do
    [ -z "$line" ] || echo "::error::${line}" >&2
  done <<< "$drift"
  echo "The repository owner applies the rules with: scripts/branch_protection.sh apply-ruleset" >&2
  outcome verified-drift "the rules in force are not the committed ones"
}

show() {
  echo "Rules in force on ${REPO}@${BRANCH}:"
  read_rules || {
    echo "  (UNREADABLE — ${DETAIL})"
    outcome unverified-access "the rules could not be read"
    return $?
  }
  if [ "$BODY" = '[]' ]; then echo "  (none — the branch was read and has no rule)"; return 0; fi
  jq 'map({type, ruleset_id, parameters})' <<< "$BODY"
}

# Creates the ruleset, or updates the one of the same name. It reads first and
# writes nothing when it could not: a second ruleset of the same name, or one
# written over settings nobody saw, is worse than none.
apply_ruleset() {
  local name ids id
  name=$(jq -er '.name' "$RULESET")
  read_list "repos/${REPO}/rulesets?includes_parents=false&per_page=100" || {
    echo "::error::the rulesets could not be read: $DETAIL" >&2
    outcome unverified-access "nothing was read, so nothing was written"
    return $?
  }
  ids=$(jq -r --arg name "$name" '.[] | select(.name == $name) | .id' <<< "$BODY")
  if [ "$(grep -c . <<< "$ids")" -gt 1 ]; then
    echo "::error::more than one ruleset is named '$name'; remove one first." >&2
    outcome verified-drift "refused: it is not clear which ruleset to update"
    return $?
  fi
  id="$ids"
  if [ -n "$id" ]; then
    echo "Before (ruleset $id):"
    "$GH" api "repos/${REPO}/rulesets/${id}"
    echo
    "$GH" api -X PUT "repos/${REPO}/rulesets/${id}" --input - < "$RULESET" > /dev/null
  else
    echo "Before: no ruleset is named '$name'."
    id=$("$GH" api -X POST "repos/${REPO}/rulesets" --input - < "$RULESET" | jq -er '.id')
  fi
  echo "After (ruleset $id):"
  "$GH" api "repos/${REPO}/rulesets/${id}"
  echo
  verify
}

case "${1:-}" in
  verify)        verify ;;
  apply-ruleset) apply_ruleset ;;
  show)          show ;;
  *)             usage ;;
esac
