#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# after_merge.sh N PR — Lead (1 Dec, process review): one script for every batch, no sed copies, no migration glob.
# After PR #PR (batch N) is squash-merged:
#   1. the migrations the squash ADDED (diff master^..master, never a glob) go to dev in number order;
#   2. Pages are published when the server has the database version that master's app asks for, else
#      "WEB APP NOT PUBLISHED: ..." says why and the rest goes on;
#   3. int/milestone rN and every branch in branches_rN.txt (and their rescue/ copies) are deleted;
#   4. the next int branch: when int/v2.2-r(N+1) already exists (opened during rN's CI, stacked on rN's head),
#      it gets a bridge commit with master as second parent, whose tree is r(N+1)'s own: no force push, and its
#      diff against master is r(N+1)'s items only. The bridge is refused unless r(N+1) holds rN's merged head.
#      Otherwise r(N+1) opens at master;
#   5. APPLIED.sha256 records the applied numbers on r(N+1);
#   Steps 4 and 5 start from r(N+1) as it is at that moment and try three times; one that stays undone ends the script with
#      "AFTER_MERGE N INCOMPLETE: <steps>" and exit 6.
#   6. r(N+1) takes the refreshed data dictionary (dictionary_pickup.sh); a failure there never stops the batch.
set -u
N=${1:?batch}; PR=${2:?pr}; M=$((N+1))
S=${LEAD_TOOLS:-$HOME/.claude/lead-tools}
REF=zwzbynivewivvjmripeb
q() { perl -e 'alarm 100; exec @ARGV' supabase db query --linked --project-ref $REF "$@"; }
cd "${FACTORY_MAIN_WT:-$HOME/deskilo-wt/main}" || exit 2
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "uncommitted changes"; exit 2; }
st=$(gh pr view "$PR" --json state,headRefOid --jq '.state+" "+.headRefOid') || exit 2
case "$st" in MERGED*) ;; *) echo "PR $PR not merged: $st"; exit 2;; esac
merged_head=${st#MERGED }
git fetch -q origin --prune
echo "master $(git rev-parse --short=9 origin/master), batch head ${merged_head:0:9}"
# 4 Dec: another PR may land on master during the batch's CI (#4612 beside v3 r4). Then master's tree differs
# from the batch head, and the tree-only bridge would drop that PR from r(N+1): REALMERGE=1 merges master instead.
REALMERGE=0
git diff --quiet "$merged_head" origin/master || { [ "${ALLOW_OTHER:-0}" = 1 ] && REALMERGE=1 && echo "master has other merges: real merge into r$M"; } || { echo "master tree != batch head tree: stop (ALLOW_OTHER=1 after checking git log)"; exit 3; }
migs=$(git diff --name-only --diff-filter=A origin/master^ origin/master -- 'supabase/migrations/*.sql' | sort)
for f in $migs; do git cat-file -e "$merged_head:$f" 2>/dev/null || { echo "migration $f is not in the batch head: stop"; exit 3; }; done
echo "migrations added: ${migs:-none}"
git checkout -q --detach origin/master
for f in $migs; do
  echo "== apply $f"
  q --file "$f" >/dev/null 2>${TMPDIR:-/tmp}/deskilo_apply_err.txt || { echo "APPLY FAILED $f"; head -5 ${TMPDIR:-/tmp}/deskilo_apply_err.txt; exit 1; }
done
MISSING=""
# The published web app talks to the reference server, and master may hold another pull request whose migration has not run
# there yet. So the version the app asks for and the one the server has are compared first; the server tells its version to
# everybody, without signing in. Not equal, or not readable: the app stays as it is, and the rest of the work goes on.
app=$(git rev-parse origin/master)
in_app() { git show "$app:lib/core/$1" 2>/dev/null | tr '\n' ' '; }
want=$(in_app instance/schema_compatibility.dart | sed -n 's/.*const int requiredSchemaVersion = \([0-9]*\);.*/\1/p')
at=$(in_app backend/backend_config.dart | sed -n "s/.*String referenceUrl = *'\([^']*\)'.*/\1/p")
key=$(in_app backend/backend_config.dart | sed -n "s/.*String referenceKey = *'\([^']*\)'.*/\1/p")
have=$(curl -fsS -m 20 --retry 3 -X POST -H "apikey: $key" -H 'content-type: application/json' -d '{}' "$at/rest/v1/rpc/deskilo_schema_version" 2>/dev/null)
if [[ "$want" =~ ^[0-9]+$ ]] && [ "$want" = "$have" ]; then
  # the commit that was compared, not whatever master is when the run starts
  gh workflow run web.yml -f ref="$app" -f deploy=true && echo "pages dispatched: ${app:0:9}, database version $want" || MISSING=", publishing of the web app"
else
  [[ "$have" =~ ^[0-9]+$ ]] || have="not readable"
  echo "WEB APP NOT PUBLISHED: ${app:0:9} asks for database version ${want:-not readable}, the server has: $have"
fi
for b in "int/${MS:-v2.2}-r$N" "milestone/${MS:-v2.2}-r$N" $(cat "$S/branches_r$N.txt" 2>/dev/null); do
  for r in "$b" "rescue/$b"; do
    git ls-remote --exit-code --heads origin "$r" >/dev/null 2>&1 && git push -q origin --delete "$r" && echo "deleted $r"
  done
done
# 25 Dec (batch 274): the queue merged an item into r(N+1) in the minute this script wrote there; three pushes were refused
# and it still said DONE. Each step now starts from the branch as it is at that moment, tries three times, and a step that
# stays undone is named: INCOMPLETE. The autopilot then holds the next merge into master until the Lead has looked.
IB="int/${MS:-v2.2}-r$M"
onto() { # WHAT BUILDER: BUILDER makes its commits on the fresh tip of r(N+1), then they are pushed; it answers 9 for "nothing to do"
  local what=$1 i rc
  for i in 1 2 3; do
    git fetch -q origin --prune || { sleep 5; continue; }
    if git rev-parse -q --verify "origin/$IB" >/dev/null; then git checkout -q -B "$IB" "origin/$IB"; else git checkout -q -B "$IB" origin/master; fi || break
    "$2"; rc=$?
    [ $rc = 9 ] && { echo "$what: nothing to do"; return 0; }
    [ $rc = 0 ] || break
    git push -q origin "HEAD:refs/heads/$IB" 2>/dev/null && return 0
    echo "$what: r$M moved while this was written (try $i of 3)"; sleep "${AM_WAIT:-5}"
  done
  git reset -q --hard; echo "$what: NOT DONE"; MISSING="$MISSING, $what"; return 1
}
bridge() {
  local c
  git rev-parse -q --verify "origin/$IB" >/dev/null || return 0   # r(N+1) opens at master
  git merge-base --is-ancestor "$merged_head" HEAD || { echo "r$M lacks r$N's merged head ${merged_head:0:9}: merge it into r$M first"; exit 4; }
  git merge-base --is-ancestor origin/master HEAD && return 9
  if [ $REALMERGE = 1 ]; then
    # Apply only what master has beyond the batch (the other PRs) onto r(N+1); a plain merge would bring back lines
    # r(N+1) deleted after rN (4 Dec, v3 r5). The commit gets master as second parent, as the bridge does.
    git diff --binary "$merged_head" origin/master | git apply --3way --index || { echo "OTHER-PR PATCH CONFLICT in r$M: resolve (git status), then commit with master as second parent and record APPLIED by hand"; exit 5; }
    c=$(git commit-tree "$(git write-tree)" -p HEAD -p origin/master -m "merge: batch $N squashed into master (#$PR) with master's other merges, batch $M continues on it")
  else
    c=$(git commit-tree "HEAD^{tree}" -p HEAD -p origin/master -m "merge: batch $N squashed into master (#$PR), batch $M continues on it")
  fi
  [ -n "$c" ] && git reset -q --hard "$c"
}
applied() {
  dart run tool/record_applied_migrations.dart --through "$last" >/dev/null 2>&1 || return 1
  git add supabase/APPLIED.sha256; git diff --cached --quiet && return 9
  git commit -qm "chore(db): the applied-migrations baseline records $nums, applied to the reference project"
}
onto "link of r$M to master" bridge && echo "r$M bridged onto master at $(git rev-parse --short=9 HEAD)"
if [ -n "$migs" ]; then
  last=$(basename "$(echo "$migs" | tail -1)" | cut -d_ -f1)
  nums=$(for f in $migs; do basename "$f" | cut -d_ -f1; done | paste -sd, - | sed 's/,\([^,]*\)$/ and \1/')
  onto "record of the applied migrations" applied && echo "APPLIED recorded through $last"
fi
# The dictionary is documentation and the next batch takes it up again: it is tried three times too, but holds nothing.
dic=1; for i in 1 2 3; do
  git fetch -q origin && git checkout -q -B "$IB" "origin/$IB" && bash "$S/dictionary_pickup.sh" "$IB" && { dic=0; break; }; sleep "${AM_WAIT:-5}"; done
[ $dic = 0 ] || echo "dictionary step skipped"
# 1 Dec (owner yes): the root checkout every session starts in follows master, so CLAUDE.md, AGENT_RULES and the skills
# are current; a local edit that would be overwritten stops this step and is reported, never discarded.
if git -C "${FACTORY_ROOT:-$HOME/orgcowrk}" checkout -q --detach origin/master 2>${TMPDIR:-/tmp}/deskilo_root_co.txt; then echo "root checkout at $(git -C "${FACTORY_ROOT:-$HOME/orgcowrk}" rev-parse --short=9 HEAD)"
else echo "ROOT NOT MOVED: $(head -3 ${TMPDIR:-/tmp}/deskilo_root_co.txt | tr '\n' ' ')"; fi
if [ -n "$MISSING" ]; then echo "AFTER_MERGE $N INCOMPLETE: ${MISSING#, }"; exit 6; fi
echo "AFTER_MERGE $N DONE"
