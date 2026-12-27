#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# tree_check.sh <int sha> <item sha> <merged sha> <round>: Asked by
# merge_item_regen.sh before it pushes to int, only for merges of the queue (TREE_CHECK is set there).
# When int holds commits that the green run of the item did not contain, whatever they touch, the merged
# commit runs the source rules and the test files the item itself adds or changes (at most five) before it is pushed.
#   TC_NAME  the item's name    TC_RUN  its green run    TC_NO_FREEZE=1  a trial by hand: do not ask whether int is frozen
# Prints one line that begins with TREE-CHECK, last. Exit: 0 push it, 1 red, 75 no verdict (the item stays READY).
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
set -u
I=${1:?int}; H=${2:?item}; M=${3:?merged}; N=${4:?round}
S=${LEAD_TOOLS:-$HOME/.claude/lead-tools}; L=$HOME/.claude/lane-tools; W=${TREE_CHECK_WT:-$S/check-wt.noindex}
start=$SECONDS; what="${TC_NAME:-item} ${H:0:10}"
waits=$(mktemp "${TMPDIR:-/tmp}/tree_waits.XXXX"); looker=""; stops=0
end() { # every line says the seconds, how many of them went into waiting for memory, and the test runs the guard stopped
  [ -z "$looker" ] || kill "$looker" 2>/dev/null
  echo "TREE-CHECK $1 $what on int ${I:0:10}: $2 ($((SECONDS - start)) s, $(($(wc -l < "$waits") * 5)) s of it waiting for memory, $stops test runs stopped)"
  rm -f "$waits"; exit "$3"
}
cd "${FACTORY_ROOT:-$HOME/orgcowrk}" || end "NO VERDICT" "no repository" 75

# What int holds beyond the tested tree. A run that cannot be read counts as "not tested": the check then runs.
T=""
[ -n "${TC_RUN:-}" ] && T=$(gh run view "$TC_RUN" --json headSha --jq .headSha 2>/dev/null)
[ -n "$T" ] && { git cat-file -e "$T^{commit}" 2>/dev/null || git fetch -q origin "$T" 2>/dev/null; }
# Everything counts, because the source rules read workflows, the wiki and the tools as well. Left out is only what the step
# after a merged batch writes by itself: the list of the migrations applied to the reference project, and the dictionary.
code=(. ':(exclude)supabase/APPLIED.sha256' ':(exclude)docs/database')
if [ -n "$T" ] && git cat-file -e "$T^{commit}" 2>/dev/null; then
  new=$(git rev-list --no-merges --full-history "$T..$I" -- "${code[@]}" | wc -l | tr -d ' ')
  # The bridge onto master brings a batch as one new commit with the content int had already: no difference, no check.
  if [ "$new" = 0 ] || git diff --quiet "$(git merge-base "$T" "$I")" "$I" -- "${code[@]}"; then
    end SKIPPED "nothing on int that run $TC_RUN did not hold" 0
  fi
else new="an unknown number of"; fi

# One worktree of its own, kept between the checks: the train builds in train-wt meanwhile.
if [ ! -e "$W/.git" ]; then
  [ "$(df -m /System/Volumes/Data | awk 'NR==2{print $4}')" -ge 16384 ] || end "NO VERDICT" "less than 16 GB of disk for the worktree" 75
  git worktree add -q --detach --lock --reason "Lead: tree_check.sh" "$W" "$M" || end "NO VERDICT" "no worktree" 75
fi
cd "$W" || end "NO VERDICT" "no worktree" 75
old=$(git rev-parse HEAD)
git checkout -q -f --detach "$M" && git clean -fdq || end "NO VERDICT" "the merged commit cannot be checked out" 75
if [ ! -e .dart_tool/package_config.json ] || ! git diff --quiet "$old" "$M" -- '*pubspec.yaml' '*pubspec.lock'; then
  python3 scripts/worktree_prepare.py --resolve > "$S/tree_check_prepare.log" 2>&1 </dev/null
else flutter pub get --offline > "$S/tree_check_prepare.log" 2>&1 </dev/null; fi
git checkout -q -- .

# Looks every five seconds whether a job of this worktree waits for its room in the memory budget (ram.py tells no time).
( while kill -0 $$ 2>/dev/null; do python3 "$L/ram.py" status 2>/dev/null | grep '^ *waits' | grep -qF "$(basename "$W")" && echo x >> "$waits"; sleep 5; done ) >/dev/null 2>&1 &
looker=$!; disown "$looker"   # bash says nothing when it ends
log=$S/tree_check_last.log; : > "$log"
python3 "$L/rules.py" >> "$log" 2>&1 </dev/null; rc=$?
red=""   # a red of the rules does not end the check: the lane hears of every failing test at once
case $rc in
  0|1) rules=$(grep -oE '^rules: [0-9]+ tests' "$log" | tail -1)
     [ $rc = 0 ] || red="$(grep '^RED ' "$log" | head -3 | cut -c5-200 | tr '\n' ';')"
     # A crash of the program ends with 1 as well: without a count, or red without a name, it has not answered.
     [ -n "$rules" ] && { [ $rc = 0 ] || [ -n "$red" ]; } || end "NO VERDICT" "rules.py exit $rc without a count or a named red" 75 ;;
  *) end "NO VERDICT" "rules.py exit $rc: $(grep '^rules:' "$log" | tail -1 | cut -c1-120)" 75 ;;
esac

# The item's own test files, the ones it changed most first. The rules above have run those of test/lint already.
left=$(python3 "$L/rules.py" --left 2>/dev/null </dev/null | sed -nE 's/^  left to CI: ([^ ]+) .*/\1/p')
files=(); whole=(); more=0
while read -r f; do
  [ -f "$f" ] || continue
  case "$f" in
    test/browser/*) continue ;;
    test/lint/*|test/i18n/*) echo "$left" | grep -qxF "$f" || continue ;;
  esac
  # A file that opens the whole app needs up to 3.6 GB: the run of the batch has it.
  case "$f" in test/ux/*) whole+=("$f"); continue ;; esac
  if grep -qE 'DeskiloApp\(|DemoGate\(|pump(Me|Calendar)App\(|helpers/demo_' "$f"; then whole+=("$f"); continue; fi
  if [ ${#files[@]} -lt 5 ]; then files+=("$f"); else more=$((more + 1)); fi
done < <(git diff --numstat --no-renames --diff-filter=AM "$I...$H" -- test | awk -F'\t' '$3 ~ /_test\.dart$/{print $1+$2 "\t" $3}' | sort -k1,1rn -k2 | cut -f2)
out=""; [ ${#whole[@]} = 0 ] || out=", left out (whole app): ${whole[*]}"; [ $more = 0 ] || out="$out, $more more left to CI"
if [ ${#files[@]} -gt 0 ]; then
  bash "$L/tests.sh" "${files[@]}" >> "$log" 2>&1 </dev/null; rc=$?
  # The first compile of a tree can pass the memory guard's limit; the second one starts from what the first has built.
  [ $rc != 99 ] || { stops=1; cat "$log" >> "$log.99"; bash "$L/tests.sh" "${files[@]}" >> "$log" 2>&1 </dev/null; rc=$?; [ $rc != 99 ] || stops=2; }
  bad=$(grep '^FAILED ' "$log" | sed "s#$W/##" | head -3 | cut -c8-240 | tr '\n' ';')
  if [ $rc = 1 ] && [ -n "$bad" ]; then red="$red $bad"; rc=0; fi
  [ $rc = 0 ] || [ -n "$red" ] || end "NO VERDICT" "tests.sh exit $rc, log $log" 75
fi
[ -z "$red" ] || end RED "$red log $log" 1
# The check takes minutes: a batch may have opened meanwhile, and a merge onto its int would be lost.
if [ "${TC_NO_FREEZE:-0}" = 0 ] && git ls-remote --exit-code origin "refs/heads/milestone/v3-r$N" >/dev/null 2>&1; then
  end LATE "green, but batch $N opened meanwhile; the next pass merges onto the next int" 75
fi
end GREEN "$new new commits, $rules, ${#files[@]} test files$out" 0
