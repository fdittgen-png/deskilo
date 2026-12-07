#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# autopilot.sh N — Lead 6 Dec (owner: "CI never idle; you must intervene"). The batch pipeline runs without the Lead:
#   PR open for batch N → wait for checks → green: squash-merge at the checked head, after_merge N, then at once
#   open batch N+1's PR from int/v3-r(N+1) if it holds anything, and start int/v3-r(N+2) at the same sha.
#   Red, no checks, or a step failing: stop and print why (the Lead routes it). Body: $S/pr_v3_rN.md if the Lead
#   wrote one, else built from the lane commits' subjects and their Closes/Refs.
set -u
S=${LEAD_TOOLS:-$HOME/.claude/lead-tools}
N=${1:?batch}
cd "${FACTORY_ROOT:-$HOME/orgcowrk}" || exit 2
log() { echo "$(date '+%H:%M') $*"; }
open_pr() { # $1 = batch
  local k=$1 h body
  git fetch -q origin --prune
  git rev-parse -q --verify "origin/int/v3-r$k" >/dev/null || { log "no int/v3-r$k"; return 1; }
  if git diff --quiet origin/master "origin/int/v3-r$k"; then log "int/v3-r$k is empty; waiting for a READY"; return 1; fi
  h=$(git rev-parse "origin/int/v3-r$k")
  body=$S/pr_v3_r$k.md
  if [ ! -s "$body" ]; then
    { echo "v3 batch $k."; echo;
      git log --no-merges --format='- %s' origin/master.."$h" | grep -vE '^- (Merge|chore\(int\)|record applied)' | sort -u | head -40
      echo; git log --no-merges --format='%b' origin/master.."$h" | grep -oE '(Closes|Refs) #[0-9]+' | sort -u | tr '\n' ' '
      echo; echo; echo "The lanes ran their quick rule checks and touched tests; CI runs the whole suite."; } > "$body"
  fi
  git push -q origin "${h}:refs/heads/milestone/v3-r$k" 2>/dev/null
  PR=$(gh pr create --base master --head "milestone/v3-r$k" --title "v3 batch $k: $(head -1 "$body" | sed 's/^v3 batch [0-9]*: *//' | cut -c1-200)" --body-file "$body" | tail -1 | grep -oE '[0-9]+$')
  [ -n "$PR" ] || { log "PR create failed for r$k"; return 2; }
  git ls-remote --exit-code -q origin "refs/heads/int/v3-r$((k+1))" >/dev/null || git push -q origin "${h}:refs/heads/int/v3-r$((k+1))" 2>/dev/null
  log "OPENED batch $k PR #$PR at ${h:0:10}; int/v3-r$((k+1)) started"
  echo "$PR" > "$S/autopilot_pr_r$k"
}
while :; do
  PR=$(gh pr list --state open --head "milestone/v3-r$N" --json number,isCrossRepository --jq '[.[]|select(.isCrossRepository|not)][0].number // empty')
  if [ -z "$PR" ]; then open_pr "$N" || { sleep 300; continue; }; PR=$(cat "$S/autopilot_pr_r$N"); fi
  head=$(gh pr view "$PR" --json headRefOid --jq .headRefOid)
  # only a same-repository PR whose head is this batch's own int head is merged
  git fetch -q origin
  trusted=$(git rev-parse -q --verify "origin/int/v3-r$N")
  meta=$(gh pr view "$PR" --json isCrossRepository,headRepositoryOwner --jq '"\(.isCrossRepository) \(.headRepositoryOwner.login)"')
  owner=$(gh repo view --json owner --jq .owner.login)
  [ "$meta" = "false $owner" ] && [ "$head" = "$trusted" ] || { log "UNTRUSTED batch $N PR #$PR: $meta, head ${head:0:10}, int ${trusted:0:10}"; exit 1; }
  log "watching batch $N PR #$PR at ${head:0:10}"
  bash "$S/watch_pr.sh" "$PR" > "$S/autopilot_watch_r$N.log" 2>&1; w=$?
  if [ "$w" = 1 ] && [ ! -e "$S/autopilot_rerun_r$N" ]; then
    run=$(gh pr checks "$PR" --json link,state --jq '[.[]|select(.state=="FAILURE")|.link]|first' | grep -oE "runs/[0-9]+" | cut -d/ -f2)
    if [ -n "$run" ] && gh run view "$run" --log-failed 2>/dev/null | grep -q "did not finish (cancelled"; then
      touch "$S/autopilot_rerun_r$N"; gh run rerun "$run" --failed && { log "batch $N: a job hit its time limit; rerun once"; sleep 120; continue; }
    fi
  fi
  [ "$w" = 0 ] || { log "RED batch $N PR #$PR (watch exit $w)"; tail -8 "$S/autopilot_watch_r$N.log"; exit 1; }
  now=$(gh pr view "$PR" --json headRefOid --jq .headRefOid)
  [ "$now" = "$head" ] || { log "head moved during checks; watching again"; continue; }
  gh pr merge "$PR" --squash --match-head-commit "$head" || { log "MERGE FAILED #$PR"; exit 1; }
  log "MERGED batch $N PR #$PR"
  ALLOW_OTHER=1 MS=v3 bash "$S/after_merge.sh" "$N" "$PR" > "$S/autopilot_after_r$N.log" 2>&1 || { log "AFTER_MERGE $N stopped"; tail -6 "$S/autopilot_after_r$N.log"; exit 1; }
  grep -q "AFTER_MERGE $N DONE" "$S/autopilot_after_r$N.log" || { log "AFTER_MERGE $N incomplete"; tail -6 "$S/autopilot_after_r$N.log"; exit 1; }
  log "AFTER_MERGE $N DONE: $(grep -E 'migrations added|bridged' "$S/autopilot_after_r$N.log" | tr '\n' ' ')"
  N=$((N+1))
done
