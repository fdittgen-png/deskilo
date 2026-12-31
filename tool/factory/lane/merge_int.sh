#!/bin/zsh
# SPDX-License-Identifier: AGPL-3.0-or-later
# Merge the newest int/v3-rN into the current worktree, and STOP on any conflict (lane C, 10 Dec: a conflicted ARB
# fragment was committed by a later `git add -A`, and #4815 went red twice). Prints the int ref merged on success.
# 22 Dec: three generated files no longer stop it, because nobody has to think about them:
#   contract.txt                 decided line by line (contract_merge.py); both sides changed one routine: it stops
#   schema_compatibility.dart    the number of the highest migration, when that number is all that differs
#   bundle.json                  int's copy for now; regen.sh or check.sh builds it from the merged tree
# 31 Dec: the store's release text (one line, so two additions at its end are always a conflict) gets both additions
#   (notes_join.py); a sentence changed or taken out, or more than the store takes: it stops
# started with bash it stopped at its first line and looked like "nothing to merge": it takes its own shell
[ -n "${ZSH_VERSION:-}" ] || exec zsh "$0" "$@"
set -u
T=${0:A:h}
git fetch -q origin || exit 2
N=$(git branch -r | grep -oE "origin/int/v3-r[0-9]+" | sort -V | tail -1)
[ -n "$N" ] || { echo "merge_int: no int ref" >&2; exit 2; }

# Settles one file git left in conflict, when it is one of those above.
settle() {
  local d
  case "$1" in
    assets/instance/contract.txt)
      d=$(mktemp -d)
      git show ":1:$1" > $d/base && git show ":2:$1" > $d/ours && git show ":3:$1" > $d/theirs \
        && python3 -I "$T/contract_merge.py" $d/ours $d/base $d/theirs > $d/merged && cp $d/merged "$1" && git add "$1" ;;
    lib/core/instance/schema_compatibility.dart)
      d=$(mktemp -d)
      local s m=$(ls supabase/migrations | grep -oE '^[0-9]+' | sort -n | tail -1 | sed 's/^0*//')
      for s in 1 2 3; do git show ":$s:$1" | sed -E 's/^(const int requiredSchemaVersion = )[0-9]+;/\10;/' > $d/$s || return 1; done
      cmp -s $d/1 $d/2 && cmp -s $d/1 $d/3 && sed -E "s/^(const int requiredSchemaVersion = )0;/\1$m;/" $d/1 > "$1" && git add "$1" ;;
    fastlane/metadata/ios/*/release_notes.txt)
      d=$(mktemp -d)
      git show ":1:$1" > $d/base && git show ":2:$1" > $d/ours && git show ":3:$1" > $d/theirs \
        && python3 -I "$T/notes_join.py" $d/base $d/ours $d/theirs > $d/joined && cp $d/joined "$1" && git add "$1" ;;
    assets/instance/bundle.json) git checkout -q --theirs "$1" && git add "$1" ;;
    *) return 1 ;;
  esac
}

if ! git merge -q --no-edit "$N" >/dev/null 2>&1; then
  settled=()
  for f in ${(f)"$(git diff --name-only --diff-filter=U)"}; do settle "$f" && settled+=("$f"); done
  if [ -n "$(git diff --name-only --diff-filter=U)" ] || ! git rev-parse -q --verify MERGE_HEAD >/dev/null; then
    echo "merge_int: CONFLICT merging $N -- resolve by hand, then check: git grep -n '^<<<<<<<'" >&2
    git diff --name-only --diff-filter=U >&2
    [ ${#settled} -gt 0 ] && echo "merge_int: settled already, nothing to do there: $settled" >&2
    exit 1
  fi
  git commit -q --no-edit || exit 1
  echo "merge_int: settled $settled; build the bundle now: bash ~/.claude/lane-tools/regen.sh, then commit" >&2
fi
if git grep -qn '^<<<<<<<\|^>>>>>>>' -- . ; then
  echo "merge_int: conflict markers in the tree:" >&2; git grep -n '^<<<<<<<\|^>>>>>>>' -- . >&2; exit 1
fi
# 26 Dec: two items were green before this merge and red in the train after it, by a table and a count the other side had
# changed. The source rules see that in a minute.
echo "merge_int: a check from before this merge no longer covers the source rules. If no check follows, run: python3 ~/.claude/lane-tools/rules.py  and write 'rules green on <sha>' into the READY note" >&2
echo "$N"
