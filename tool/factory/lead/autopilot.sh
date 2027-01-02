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
# gh prints no log with colours in it unless it is told to (since version 2.108); an older one does not know the option.
RAW=$(gh api --help 2>/dev/null | grep -o -e '--allow-escape-sequences' | head -1)
# 25 Dec: reads a job's log and says which words of a runner fault stand in it, and in which line; exit 1 when none do.
# The job's own printed script (colour mark 36;1m, and the "Run" line above it) is left out: "quality · database" prints a
# grep for these very words, so every red of that job counted as a fault of the runner and ran again.
runner_fault() {
  awk '/\033\[36;1m/ || /##\[group\]Run / { next }
    match($0, /did not finish \(cancelled|address already in use|failed to set up container networking|runner has received a shutdown signal/) {
      print "\"" substr($0, RSTART, RLENGTH) "\" in line " NR; f = 1; exit }
    # A fetch that git gave up as too slow counts only when it ended the job: checkout tries again by itself, and a job
    # that got its code on a later try and is red for another reason must not run again for this one.
    match($0, /Operation too slow\. Less than [0-9]+ bytes\/sec/) { slow = substr($0, RSTART, RLENGTH); at = NR }
    slow != "" && /##\[error\].*git.* failed with exit code/ { print "\"" slow "\" in line " at; f = 1; exit }
    END { exit !f }'
}
# The commits that belong to a batch alone, from the head of the batch before ($1) to its own ($2). Left out is what master
# has already: the work of others comes in with each merge of master, and its "Closes" would stand in this batch's text
# again (batch 355 named 30 issues of other pull requests). A "v3 batch N:" subject is the squash of an earlier batch.
own_commits() {
  git log --no-merges --format='%H %s' "$1..$2" --not origin/master | grep -vE '^[0-9a-f]+ v3 batch [0-9]+:' | cut -d' ' -f1
}
open_pr() { # $1 = batch
  local k=$1 h body
  git fetch -q origin --prune
  git rev-parse -q --verify "origin/int/v3-r$k" >/dev/null || { log "no int/v3-r$k"; return 1; }
  if [ -z "$(git diff --name-only origin/master..."origin/int/v3-r$k" | grep -v '^supabase/APPLIED.sha256$')" ]; then log "int/v3-r$k is empty; waiting for a READY"; return 1; fi
  # 14 Dec (owner): fewer, fuller batches. The PR opens at >=5 items in int or 75 min after its first item,
  # whichever comes first; migrations do not force an early batch. BATCH_MIN_ITEMS / BATCH_MAX_MIN override.
  local items first age
  items=$(grep -cE "MERGED .* → r$k " "$S/merge_queue.log")
  first=$(grep -m1 -E "MERGED .* → r$k " "$S/merge_queue.log" | cut -c1-11)
  age=0; [ -n "$first" ] && age=$(( ( $(date +%s) - $(date -j -f "%Y-%m-%d %H:%M" "$(date +%Y)-$first" +%s 2>/dev/null || date +%s) ) / 60 ))
  # 14 Dec (owner deadline): a batch holding a PRIORITY_ITEMS item opens at once
  local prio=0; [ -s "$S/PRIORITY_ITEMS" ] && grep -E "MERGED .* → r$k " "$S/merge_queue.log" | awk '{print $4}' | grep -qE -f "$S/PRIORITY_ITEMS" && prio=1
  # 21 Dec 12:43 (coordinator): when the queue is idle (no refs/ready, no train in flight) nothing more is coming soon,
  # so the batch opens after BATCH_IDLE_MIN (45) instead of BATCH_MAX_MIN (75)
  local maxm=${BATCH_MAX_MIN:-75} idle=""
  if [ -z "$(git ls-remote origin 'refs/ready/*' | head -1)" ] && ! awk -F'\t' '$4 ~ /^(running|dbcheck|dbgreen|dbpar)$/' "$S/trains.tsv" | grep -q .; then
    maxm=${BATCH_IDLE_MIN:-45}; idle=" (queue idle)"; fi
  if [ $prio = 0 ] && [ "$items" -lt "${BATCH_MIN_ITEMS:-5}" ] && [ "$age" -lt "$maxm" ]; then
    log "batch $k holds $items item(s), first ${age} min ago: waits for ${BATCH_MIN_ITEMS:-5} items or $maxm min$idle"; return 1
  fi
  h=$(git rev-parse "origin/int/v3-r$k")
  body=$S/pr_v3_r$k.md
  # #4765: master holds earlier batches only as squashes, so origin/master..h listed every earlier batch's commits.
  # The base is the previous batch's merged PR head: everything in it shipped before this batch.
  local base=origin/master prevpr
  prevpr=$(cat "$S/autopilot_pr_r$((k-1))" 2>/dev/null) && base=$(gh pr view "$prevpr" --json headRefOid --jq .headRefOid 2>/dev/null || echo origin/master)
  git cat-file -e "$base^{commit}" 2>/dev/null || base=origin/master
  if [ ! -s "$body" ]; then
    # The squash of the previous batch reaches r(N+1) through the bridge, and its body carries every Closes it
    # shipped, so it would close those issues again (a reopened one too) and the list grew every batch.
    local own; own=$(own_commits "$base" "$h")
    { echo "v3 batch $k."; echo;
      [ -n "$own" ] && git log --no-walk=unsorted --format='- %s' $own | grep -vE '^- (Merge|chore\(int\)|record applied)' | sort -u | head -40
      echo; [ -n "$own" ] && git log --no-walk=unsorted --format='%b' $own | grep -oE '(Closes|Refs) #[0-9]+' | sort -u | tr '\n' ' '
      echo; echo; echo "The lanes ran their quick rule checks and touched tests; CI runs the whole suite."; } > "$body"
  fi
  # 13 Dec (owner): a batch's squash must never revert what landed on master meanwhile (direct README commits did):
  # merge master into the batch first; a conflict stops and is logged for the Lead
  if ! git merge-base --is-ancestor origin/master "$h"; then
    local W; W=$(mktemp -d "${TMPDIR:-/tmp}/ap_sync.XXXX"); rmdir "$W"; git worktree add -q --detach "$W" "$h" || return 2
    if (cd "$W" && git merge -q --no-edit origin/master -m "merge master into batch $k before its PR" >/dev/null 2>&1); then
      h=$(git -C "$W" rev-parse HEAD); git push -q origin "${h}:refs/heads/int/v3-r$k" && log "batch $k: master merged in before the PR (${h:0:10})"
    else log "batch $k: master does not merge cleanly into the batch; Lead resolves"; git -C "$W" merge --abort 2>/dev/null; git worktree remove --force "$W"; return 2; fi
    git worktree remove --force "$W"
    [ -z "$(git diff --name-only origin/master..."$h" | grep -v '^supabase/APPLIED.sha256$')" ] && { log "batch $k: nothing of its own once master is in; waiting for a READY"; return 1; }
  fi
  git push -q origin "${h}:refs/heads/milestone/v3-r$k" 2>/dev/null
  PR=$(gh pr create --base master --head "milestone/v3-r$k" --title "v3 batch $k: $(head -1 "$body" | sed 's/^v3 batch [0-9]*: *//' | cut -c1-200)" --body-file "$body" | tail -1 | grep -oE '[0-9]+$')
  [ -n "$PR" ] || { log "PR create failed for r$k"; return 2; }
  git ls-remote --exit-code -q origin "refs/heads/int/v3-r$((k+1))" >/dev/null || git push -q origin "${h}:refs/heads/int/v3-r$((k+1))" 2>/dev/null
  log "OPENED batch $k PR #$PR at ${h:0:10}; int/v3-r$((k+1)) started"
  # 23 Dec (coordinator): a browser walk of this batch, beside the PR; nothing waits for it. Its last line says GREEN or RED
  bash "$S/walk_batch.sh" "$k" "$h" >> "$S/walk_batch.log" 2>&1 &
  # the database tests of this batch on a later day, beside the PR; nothing waits for them. DAYS GREEN or DAYS RED in the same log
  bash "$S/day_batch.sh" "$k" "$h" >> "$S/walk_batch.log" 2>&1 &
  # says in the log whether a generated file of this batch is out of date; nothing waits for it, the Lead repairs it
  bash "$S/batch_generated.sh" "$k" 2>&1 &
  echo "$PR" > "$S/autopilot_pr_r$k"
}
while :; do
  PR=$(gh pr list --state open --head "milestone/v3-r$N" --json number,isCrossRepository --jq '[.[]|select(.isCrossRepository|not)][0].number // empty')
  if [ -z "$PR" ]; then open_pr "$N" || { sleep 120; continue; }; PR=$(cat "$S/autopilot_pr_r$N"); fi
  head=$(gh pr view "$PR" --json headRefOid --jq .headRefOid)
  # only a same-repository PR whose head is this batch's own int head is merged
  git fetch -q origin
  trusted=$(git rev-parse -q --verify "origin/int/v3-r$N")
  meta=$(gh pr view "$PR" --json isCrossRepository,headRepositoryOwner --jq '"\(.isCrossRepository) \(.headRepositoryOwner.login)"')
  owner=$(gh repo view --json owner --jq .owner.login)
  # 13 Dec: a queue merge can land on int in the moment the PR opens; when the PR head is an ancestor of int (a pure
  # fast-forward of the same batch), move the milestone to int's head instead of stopping
  if [ "$meta" = "false $owner" ] && [ "$head" != "$trusted" ] && git merge-base --is-ancestor "$head" "$trusted"; then
    git push -q origin "${trusted}:refs/heads/milestone/v3-r$N" && log "batch $N PR #$PR: int moved ahead (${head:0:10} → ${trusted:0:10}), milestone fast-forwarded"
    sleep 20; continue
  fi
  [ "$meta" = "false $owner" ] && [ "$head" = "$trusted" ] || { log "UNTRUSTED batch $N PR #$PR: $meta, head ${head:0:10}, int ${trusted:0:10}"; exit 1; }
  log "watching batch $N PR #$PR at ${head:0:10}"
  bash "$S/watch_pr.sh" "$PR" "$N" > "$S/autopilot_watch_r$N.log" 2>&1; w=$?
  if [ "$w" = 1 ] && [ ! -e "$S/autopilot_rerun_r$N" ]; then
    run=$(gh pr checks "$PR" --json link,state --jq '[.[]|select(.state=="FAILURE")|.link]|first' | grep -oE "runs/[0-9]+" | cut -d/ -f2)
    # 9 Dec: the runner's Docker port clash (address already in use / container networking) is infrastructure, too
    # --log-failed misses the Docker start error; read each failed job's own log through the API
    found=""; while IFS=$'\t' read -r j name; do
      [ -n "$j" ] || continue
      hit=$(gh api "repos/{owner}/{repo}/actions/jobs/$j/logs" $RAW 2>/dev/null | runner_fault) && { found="$hit of the log of '$name' (job $j)"; break; }
    done < <([ -n "$run" ] && gh run view "$run" --json jobs --jq '.jobs[]|select(.conclusion=="failure")|"\(.databaseId)\t\(.name)"' 2>/dev/null)
    if [ -n "$found" ]; then
      touch "$S/autopilot_rerun_r$N"; gh run rerun "$run" --failed && {
        # the Lead's message about the batch repeats this line, so that nobody looks for the reason again
        echo "$(date '+%m-%d %H:%M') run $run was run again once: $found" >> "$S/autopilot_note_r$N"
        log "batch $N: a job hit its time limit or a fault of the runner; rerun once: $found"; sleep 120; continue; }
    fi
  fi
  # 9 Dec (strategy): a red no longer stops the pipeline. Log it, then wait for the Lead's fix (a new head) and watch
  # again; the process never needs a restart.
  if [ "$w" != 0 ]; then
    log "RED batch $N PR #$PR at ${head:0:10} (watch exit $w); waiting for a new head"; tail -8 "$S/autopilot_watch_r$N.log"
    # wake on a new head OR on a rerun (a check goes back to pending/queued on the same head)
    while [ "$(gh pr view "$PR" --json headRefOid --jq .headRefOid 2>/dev/null)" = "$head" ] \
      && [ "$(gh pr checks "$PR" --json state --jq '[.[]|select(.state=="PENDING" or .state=="QUEUED" or .state=="IN_PROGRESS")]|length' 2>/dev/null)" = 0 ]; do sleep 90; done
    log "batch $N head moved or a rerun started; watching again"; continue
  fi
  now=$(gh pr view "$PR" --json headRefOid --jq .headRefOid)
  [ "$now" = "$head" ] || { log "head moved during checks; watching again"; continue; }
  if [ -e "$S/autopilot_incomplete" ]; then
    log "batch $N is green and waits: $(cat "$S/autopilot_incomplete")"
    while [ -e "$S/autopilot_incomplete" ]; do sleep 30; done
    log "batch $N: autopilot_incomplete is removed; checking again"; continue
  fi
  # 1 Jan 2027 (owner): a green batch is merged only when those checks ran with the newest master in it. 10: it took master
  # in, so its head moved (the milestone follows at the top of the loop) and the checks run again.
  tm=$(bash "$S/take_master.sh" "$N" 2>&1); rc=$?; [ -z "$tm" ] || log "batch $N: $tm"
  case $rc in
    0) ;;
    10) git fetch -q origin; [ "$(git rev-parse "origin/int/v3-r$N")" = "$head" ] || continue ;;
    *) was=$(git ls-remote origin "refs/heads/int/v3-r$N" "refs/heads/int/v3-r$((N+1))" refs/heads/master)
       log "batch $N PR #$PR is green and waits (take_master exit $rc): the Lead merges master in"
       while [ "$(git ls-remote origin "refs/heads/int/v3-r$N" "refs/heads/int/v3-r$((N+1))" refs/heads/master)" = "$was" ]; do sleep 90; done
       continue ;;
  esac
  # The squash commit text is the curated PR body, not GitHub's default (every commit message):
  # a reverted item's own "Closes #N" rode in through its commit text and closed its issue anyway.
  bf="$S/autopilot_squash_body_r$N.md"; gh pr view "$PR" --json body --jq .body > "$bf" 2>/dev/null
  [ -s "$bf" ] || { log "EMPTY PR BODY #$PR: not merging without the curated body"; exit 1; }
  gh pr merge "$PR" --squash --match-head-commit "$head" --body-file "$bf" || { log "MERGE FAILED #$PR"; exit 1; }
  log "MERGED batch $N PR #$PR"
  ALLOW_OTHER=1 MS=v3 bash "$S/after_merge.sh" "$N" "$PR" > "$S/autopilot_after_r$N.log" 2>&1; am=$?
  # 25 Dec: a step after the merge stayed undone. Trains and the next batch's PR go on; only its merge waits (autopilot_incomplete, above)
  if [ $am = 6 ]; then
    grep "AFTER_MERGE $N INCOMPLETE" "$S/autopilot_after_r$N.log" | tail -1 > "$S/autopilot_incomplete"
    log "$(cat "$S/autopilot_incomplete"); the next merge into master waits until autopilot_incomplete is removed"; N=$((N+1)); continue
  fi
  [ $am = 0 ] || { log "AFTER_MERGE $N stopped"; tail -6 "$S/autopilot_after_r$N.log"; exit 1; }
  grep -q "AFTER_MERGE $N DONE" "$S/autopilot_after_r$N.log" || { log "AFTER_MERGE $N incomplete"; tail -6 "$S/autopilot_after_r$N.log"; exit 1; }
  log "AFTER_MERGE $N DONE: $(grep -E 'migrations added|bridged' "$S/autopilot_after_r$N.log" | tr '\n' ' ')"
  N=$((N+1))
done
