#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# merge_item.sh <branch> <message>: Merges a READY branch into the newest unfrozen int/v3-rN.
# The code-health line lists (one entry per line, order kept from the base) conflict whenever two splits each delete
# or add an entry next to each other. They are merged as line sets: base − deleted by either side + added by either
# side, in base order with additions where their side placed them. Any other conflict stops the merge untouched.
set -u
B=${1:?branch}; MSG=${2:?message}; S=${LEAD_TOOLS:-$HOME/.claude/lead-tools}
SETS='docs/testing/DEMO_COVERAGE.md docs/design/CODE_HEALTH_BUDGET_REASONS.txt test/lint/code_health_growth_markers.txt test/lint/country_literals_baseline.txt'
cd "${FACTORY_ROOT:-$HOME/orgcowrk}" || exit 2
. "$S/audit_refresh.sh"
git fetch -q origin "$B" 'refs/heads/int/v3-r*:refs/remotes/origin/int/v3-r*' || exit 2
N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)
git ls-remote --exit-code origin "refs/heads/milestone/v3-r$N" >/dev/null && { echo "int/v3-r$N is frozen: stop"; exit 3; }
H=$(git rev-parse "origin/$B"); I=$(git rev-parse "origin/int/v3-r$N")
# 27 Dec (Lead, fault fix): a queue branch left over from an older hand-in would be merged in place of the commit that was tested
[ -z "${WANT_SHA:-}" ] || [ "$H" = "$WANT_SHA" ] || { echo "the branch $B holds ${H:0:10}, not the tested ${WANT_SHA:0:10}: stop"; exit 4; }
# 27 Dec (Lead, decided by the coordinator): the queue names a check of the merged commit; it says no before anything is pushed
tree_ok() { [ -z "${TREE_CHECK:-}" ] || bash "$TREE_CHECK" "$I" "$H" "$1" "$N" </dev/null; }
# 25 Dec: a merge without a conflict can still leave L10N_AUDIT.md stale (audit_refresh.sh); then the way with a worktree is taken
audit_needs . "$I" "$H" && REGEN_AUDIT=1
if [ "${REGEN_AUDIT:-0}" = 0 ] && T=$(git merge-tree --write-tree "$I" "$H" 2>/dev/null); then
  C=$(git commit-tree "$T" -p "$I" -p "$H" -m "$MSG") && { tree_ok "$C" || exit $?; } && git push -q origin "${C}:refs/heads/int/v3-r$N" && echo "MERGED r$N $C"; exit $?
fi
W=$(mktemp -d "${TMPDIR:-/tmp}/merge_item.XXXX"); rmdir "$W"
git worktree add -q --detach "$W" "$I" || exit 2
GEN_WHY=$(mktemp "${TMPDIR:-/tmp}/gen_why.XXXX")
cleanup() { cd "${FACTORY_ROOT:-$HOME/orgcowrk}" && git worktree remove --force "$W"; rm -f "$GEN_WHY"; }
# 25 Dec (Lead, with the coordinator): the generators run inside the memory budget (gen_run.sh). "NO ROOM" is no verdict: the
# queue leaves the item READY. Any other stop names the generator that failed.
gen() { bash "$S/gen_run.sh" "$GEN_WHY" "$@"; }
stop_gen() { # $1 what stopped
  local why code=4; why=$(cat "$GEN_WHY" 2>/dev/null)
  case "$why" in "no room"*) why="NO ROOM for the generators: ${why#no room: }"; code=75 ;; ?*) why="$1: generator $why — stop" ;; *) why="$1 — stop" ;; esac
  git merge --abort 2>/dev/null; cleanup; echo "$why"; exit $code
}
cd "$W"; git merge -q --no-ff --no-commit "$H" >/dev/null 2>&1
for f in $(git diff --name-only --diff-filter=U); do
  # a generated file is rebuilt from the merged tree by its own generator, never hand-merged
  if [ "$f" = docs/design/APPLICATION_BOUNDARIES.md ]; then
    git checkout -q --ours "$f" && gen dart run tool/dependency_map.dart >/dev/null 2>&1 && git add "$f" && echo "regenerated $f" && continue
    stop_gen "regeneration failed: $f"
  fi
  # 10 Dec (#4805 vs #4808): the guide outputs are generated from docs/guide; rebuild them after the loop
  # 12 Dec: generated from the merged tree by their generators, never hand-merged
  case "$f" in assets/instance/bundle.json) git checkout -q --ours "$f" && git add "$f" && REGEN_BUNDLE=1 && echo "will regenerate $f" && continue;; esac
  # 22 Dec (coordinator, fault fix): as in merge_queue.sh; the bundle carries the contract's digest, so it is rebuilt
  if [ "$f" = assets/instance/contract.txt ]; then
    CB=$(mktemp -d "${TMPDIR:-/tmp}/contract.XXXX")
    git show ":2:$f" > "$CB/o" && git show ":1:$f" > "$CB/b" && git show ":3:$f" > "$CB/t"       && python3 -I "$HOME/.claude/lane-tools/contract_merge.py" "$CB/o" "$CB/b" "$CB/t" > "$CB/m" && [ -s "$CB/m" ]       && cp "$CB/m" "$f" && git add "$f" && REGEN_BUNDLE=1 && rm -rf "$CB" && echo "merged $f line by line" && continue
    echo "CONFLICT in $f: both sides changed the same line — stop"; rm -rf "$CB"; git merge --abort; cleanup; exit 4
  fi
  # the schema version both sides bumped: the merged tree needs the highest migration number
  if [ "$f" = lib/core/instance/schema_compatibility.dart ]; then
    git checkout -q --ours "$f"
    if [ "$(git diff "$I" "$H" -- "$f" | grep -E '^[-+][^-+]' | grep -vc requiredSchemaVersion)" = 0 ]; then
      M=$(ls supabase/migrations | grep -oE '^[0-9]+' | sort -n | tail -1 | sed 's/^0*//')
      sed -i '' -E "s/^const int requiredSchemaVersion = [0-9]+;/const int requiredSchemaVersion = $M;/" "$f" && git add "$f" && echo "schema version set to $M" && continue
    fi
    echo "CONFLICT in $f beyond the version line — stop"; git merge --abort; cleanup; exit 4
  fi
  # 18 Dec: the code-health ratchet is regenerated on the merged tree from the higher of int's and
  # the item's counters; baseline_merge.py verify blocks if any counter would rise through the merge
  if [ "$f" = docs/design/CODE_HEALTH_BASELINE.json ]; then
    HB=$(mktemp -d "${TMPDIR:-/tmp}/health.XXXX"); git show ":2:$f" > "$HB/ours.json" && git show ":3:$f" > "$HB/theirs.json" \
      && python3 "$S/baseline_merge.py" max "$HB/ours.json" "$HB/theirs.json" > "$f" && git add "$f" && REGEN_HEALTH=1 && echo "will regenerate $f" && continue
    echo "baseline start file failed: $f — stop"; git merge --abort; cleanup; exit 4
  fi
  case "$f" in lib/features/task_recorder/domain/ui_vocabulary.g.dart|lib/features/task_recorder/presentation/ui_labels.g.dart) git checkout -q --ours "$f" && git add "$f" && REGEN_VOCAB=1 && echo "will regenerate $f" && continue;; esac
  case "$f" in "$AUDIT") git checkout -q --ours "$f" && git add "$f" && REGEN_AUDIT=1 && echo "will regenerate $f" && continue;; esac
  case "$f" in test/fixtures/surface_manifest.json) git checkout -q --ours "$f" && git add "$f" && REGEN_SURFACE=1 && echo "will regenerate $f" && continue;; esac
  case "$f" in docs/wiki/*|assets/help/*|web/guide/*.html|web/guide/*.js) git checkout -q --ours "$f" && git add "$f" && REGEN_GUIDE=1 && echo "will regenerate $f" && continue;; esac
  case " $SETS " in *" $f "*) ;; *) echo "CONFLICT outside the line lists: $f — stop"; git merge --abort; cleanup; exit 4;; esac
  python3 - "$f" <<'PY'
import subprocess, sys
f = sys.argv[1]
show = lambda s: subprocess.run(['git', 'show', f':{s}:{f}'], capture_output=True, text=True).stdout.splitlines()
base, ours, theirs = show(1), show(2), show(3)
deleted = (set(base) - set(ours)) | (set(base) - set(theirs))
out = [l for l in ours if l not in deleted]
for i, l in enumerate(theirs):
    if l not in base and l not in out:
        prev = theirs[i - 1] if i else None
        out.insert(out.index(prev) + 1 if prev in out else len(out), l)
open(f, 'w').write('\n'.join(out) + '\n')
PY
  git add "$f"; echo "line-set merged $f"
done
if [ "${REGEN_BUNDLE:-0}" = 1 ] || [ "${REGEN_VOCAB:-0}" = 1 ]; then
  flutter pub get >/dev/null 2>&1
  if [ "${REGEN_BUNDLE:-0}" = 1 ]; then gen dart run tool/build_instance.dart >/dev/null 2>&1 && git add assets/instance/bundle.json && echo "regenerated the instance bundle" || stop_gen "bundle regeneration failed"; fi
  if [ "${REGEN_VOCAB:-0}" = 1 ]; then gen dart run tool/recorder_vocabulary.dart >/dev/null 2>&1 && git add lib/features/task_recorder/domain/ui_vocabulary.g.dart lib/features/task_recorder/presentation/ui_labels.g.dart && echo "regenerated the recorder vocabulary" || stop_gen "vocabulary regeneration failed"; fi
  git checkout -q pubspec.lock 2>/dev/null
fi
# 21 Dec: the surface manifest scans the merged lib, so it is rebuilt after the vocabulary
if [ "${REGEN_SURFACE:-0}" = 1 ]; then
  flutter pub get --offline >/dev/null 2>&1 || flutter pub get >/dev/null 2>&1; git checkout -q pubspec.lock 2>/dev/null
  gen dart run tool/build_surface_manifest.dart >/dev/null 2>&1 && gen dart run tool/build_surface_manifest.dart --check >/dev/null 2>&1 \
    && git add test/fixtures/surface_manifest.json && echo "regenerated the surface manifest" \
    || stop_gen "surface manifest regeneration failed"
  git checkout -q pubspec.lock 2>/dev/null
fi
if [ "${REGEN_GUIDE:-0}" = 1 ]; then
  { gen dart run tool/build_user_guide.dart && gen dart run tool/build_help.dart && gen dart run tool/build_guide_site.dart; } >/dev/null 2>&1 \
    && git add -A docs/wiki assets/help web/guide && echo "regenerated the guide outputs" \
    || stop_gen "guide regeneration failed"
fi
if [ "${REGEN_HEALTH:-0}" = 1 ]; then
  flutter pub get --offline >/dev/null 2>&1 || flutter pub get >/dev/null 2>&1; git checkout -q pubspec.lock 2>/dev/null
  out=$(gen dart run tool/code_health.dart --baseline 2>&1); hrc=$?
  [ $hrc != 75 ] || stop_gen "CODE_HEALTH"
  if [ $hrc != 0 ] || echo "$out" | grep -q '^refused'; then echo "CODE_HEALTH ratchet refused on the merged tree: $(echo "$out" | grep -v '^refused' | head -3 | tr '\n' ' ')— stop"; git merge --abort; cleanup; exit 4; fi
  python3 "$S/baseline_merge.py" strip "$HB/ours.json" "$HB/theirs.json" docs/design/CODE_HEALTH_BASELINE.json \
    || { echo "CODE_HEALTH strip failed — stop"; git merge --abort; cleanup; exit 4; }
  bad=$(python3 "$S/baseline_merge.py" verify "$HB/ours.json" "$HB/theirs.json" docs/design/CODE_HEALTH_BASELINE.json) \
    || { echo "CODE_HEALTH counter rises through the merge: $(echo "$bad" | head -3 | tr '\n' ' ')— stop"; git merge --abort; cleanup; exit 4; }
  out=$(gen dart run tool/code_health.dart --check 2>&1); hrc=$?
  [ $hrc != 75 ] || stop_gen "CODE_HEALTH"
  echo "$out" | grep -q 'ratchet holds' \
    || { echo "CODE_HEALTH ratchet fails on the merged tree: $(echo "$out" | grep -vE 'Running build hooks|^ram:' | head -2 | tr '\n' ' ')— stop"; git merge --abort; cleanup; exit 4; }
  git add docs/design/CODE_HEALTH_BASELINE.json && echo "regenerated docs/design/CODE_HEALTH_BASELINE.json (no counter above int's or the item's; ratchet holds)"
fi
if [ "${REGEN_AUDIT:-0}" = 1 ]; then
  audit_build "$W" && echo "regenerated $AUDIT" || stop_gen "audit regeneration failed"
fi
git commit -q -m "$MSG" || { rc=$?; cleanup; exit $rc; }
tree_ok "$(git rev-parse HEAD)" || { rc=$?; cleanup; exit $rc; }
out=$(gen dart run tool/code_health.dart --check 2>&1); [ $? != 75 ] || stop_gen "CODE_HEALTH"
echo "CODE-HEALTH $(echo "$out" | grep -v '^ram:' | tail -1 | sed 's/.*Running build hooks\.*//' | cut -c1-200)"; git push -q origin "HEAD:refs/heads/int/v3-r$N" && echo "MERGED r$N $(git rev-parse HEAD)"; rc=$?
cleanup; exit $rc