#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# after_merge.sh N PR — Lead (1 Dec, process review): one script for every batch, no sed copies, no migration glob.
# After PR #PR (batch N) is squash-merged:
#   1. the migrations the squash ADDED (diff master^..master, never a glob) go to dev in number order;
#   2. Pages are published;
#   3. int/milestone rN and every branch in branches_rN.txt (and their rescue/ copies) are deleted;
#   4. the next int branch: when int/v2.2-r(N+1) already exists (opened during rN's CI, stacked on rN's head),
#      it gets a bridge commit with master as second parent, whose tree is r(N+1)'s own: no force push, and its
#      diff against master is r(N+1)'s items only. The bridge is refused unless r(N+1) holds rN's merged head.
#      Otherwise r(N+1) opens at master;
#   5. APPLIED.sha256 records the applied numbers on r(N+1);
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
gh workflow run web.yml -f ref=master -f deploy=true && echo "pages dispatched"
for b in "int/${MS:-v2.2}-r$N" "milestone/${MS:-v2.2}-r$N" $(cat "$S/branches_r$N.txt" 2>/dev/null); do
  for r in "$b" "rescue/$b"; do
    git ls-remote --exit-code --heads origin "$r" >/dev/null 2>&1 && git push -q origin --delete "$r" && echo "deleted $r"
  done
done
if git rev-parse -q --verify "origin/int/${MS:-v2.2}-r$M" >/dev/null; then
  git merge-base --is-ancestor "$merged_head" "origin/int/${MS:-v2.2}-r$M" || { echo "r$M lacks r$N's merged head ${merged_head:0:9}: merge it into r$M first"; exit 4; }
  if [ $REALMERGE = 1 ]; then
    # Apply only what master has beyond the batch (the other PRs) onto r(N+1); a plain merge would bring back lines
    # r(N+1) deleted after rN (4 Dec, v3 r5). The commit gets master as second parent, as the bridge does.
    git checkout -q -B "int/${MS:-v2.2}-r$M" "origin/int/${MS:-v2.2}-r$M" && git diff --binary "$merged_head" origin/master | git apply --3way --index || { echo "OTHER-PR PATCH CONFLICT in r$M: resolve (git status), then commit with master as second parent and record APPLIED by hand"; exit 5; }
    c=$(git commit-tree "$(git write-tree)" -p HEAD -p origin/master -m "merge: batch $N squashed into master (#$PR) with master's other merges, batch $M continues on it") && git reset -q --hard "$c"
    git push -q origin "int/${MS:-v2.2}-r$M" && echo "r$M merged with master at $(git rev-parse --short=9 HEAD)"
  else
  c=$(git commit-tree "origin/int/${MS:-v2.2}-r$M^{tree}" -p "origin/int/${MS:-v2.2}-r$M" -p origin/master -m "merge: batch $N squashed into master (#$PR), batch $M continues on it")
  git checkout -q -B "int/${MS:-v2.2}-r$M" "$c" && git push -q origin "int/${MS:-v2.2}-r$M" && echo "r$M bridged onto master at $(git rev-parse --short=9 HEAD)"
  fi
else
  git checkout -q -B "int/${MS:-v2.2}-r$M" origin/master && git push -q -u origin "int/${MS:-v2.2}-r$M" && echo "r$M open at $(git rev-parse --short=9 HEAD)"
fi
if [ -n "$migs" ]; then
  last=$(basename "$(echo "$migs" | tail -1)" | cut -d_ -f1)
  nums=$(for f in $migs; do basename "$f" | cut -d_ -f1; done | paste -sd, - | sed 's/,\([^,]*\)$/ and \1/')
  dart run tool/record_applied_migrations.dart --through "$last" >/dev/null 2>&1 && git add supabase/APPLIED.sha256 && git commit -qm "chore(db): the applied-migrations baseline records $nums, applied to the reference project" && git push -q origin "int/${MS:-v2.2}-r$M" && echo "APPLIED recorded through $last"
fi
bash "$S/dictionary_pickup.sh" "int/${MS:-v2.2}-r$M" || echo "dictionary step skipped"
# 1 Dec (owner yes): the root checkout every session starts in follows master, so CLAUDE.md, AGENT_RULES and the skills
# are current; a local edit that would be overwritten stops this step and is reported, never discarded.
if git -C "${FACTORY_ROOT:-$HOME/orgcowrk}" checkout -q --detach origin/master 2>${TMPDIR:-/tmp}/deskilo_root_co.txt; then echo "root checkout at $(git -C "${FACTORY_ROOT:-$HOME/orgcowrk}" rev-parse --short=9 HEAD)"
else echo "ROOT NOT MOVED: $(head -3 ${TMPDIR:-/tmp}/deskilo_root_co.txt | tr '\n' ' ')"; fi
echo "AFTER_MERGE $N DONE"
