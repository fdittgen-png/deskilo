#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# lane_ready.sh <worktree> <touched-tests-file> <tag>  (2e, 30 Nov; steps and map: Lead, 1 Dec)
# Steps, in order, each listing every red it finds before the lane stops:
#   tools    the lock-free tools (generators and their diffs, code_health, file_length, l10n_audit, build_instance, ARB, analyze)
#   fast     ONE guarded run of the fast group: the whole test/lint, test/i18n, test/parity, test/features/task_recorder
#            (9 of 14 gate reds were there; ~11 min, so such a red shows in minute 10, not minute 40)
#   touched  ONE guarded run of the fixed extras, prematch's picks, lane_map.txt's picks for the changed paths and the touched list
#   final    the whole test/lint again, only when lib/ or test/ changed after the last green fast group of this tag
# LANE_FROM=<step> resumes at that step (the preamble checks always run). LANE_DRY=1 prints the plan and runs no tool or test.
# LANE_INT=<ref> names the base when it is not the newest int/v2.2-r* (a branch stacked on another, or on master).
set -u
LANE_VERSION=2026-12-01T0828
echo "lane_ready v$LANE_VERSION"
WT=${1:?worktree}; TOUCHED=${2:?file with touched test paths}; TAG=${3:?tag}
S=${LANE_STATE:-$HOME/.cache/deskilo-lane}
# Lead 6 Dec: the scratchpad is pruned by the OS; helpers live in a durable folder, only run state goes to $S.
T=${LANE_TOOLS:-$HOME/.claude/lane-tools}
mkdir -p "$S"
MAP=$T/lane_map.txt
FAST="test/lint test/i18n test/parity test/features/task_recorder"
GUARD=~/.claude/hooks/guarded-flutter-test.sh
DRY=${LANE_DRY:-0}
FROM=${LANE_FROM:-tools}
case "$FROM" in tools|fast|touched|final) ;; *) echo "LANE_FROM must be tools, fast, touched or final (got $FROM)"; exit 2 ;; esac
order() { case "$1" in tools) echo 1 ;; fast) echo 2 ;; touched) echo 3 ;; final) echo 4 ;; esac; }
runs() { [ "$(order "$1")" -ge "$(order "$FROM")" ]; }
cd "$WT" || exit 2
# Lead, 1 Dec (#3732: a report of one run read by another run of the same tag): one run per tag at a time. The lock holds
# the pid and the worktree; a second run with the tag is refused naming them; a lock whose pid is gone is taken over.
LOCK=$S/${TAG}.lock
if [ "$DRY" != 1 ]; then
  if ! mkdir "$LOCK" 2>/dev/null; then
    holder=$(cat "$LOCK/pid" 2>/dev/null); where=$(cat "$LOCK/worktree" 2>/dev/null)
    if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then
      echo "TAG BUSY: tag $TAG is held by pid $holder in ${where:-?}; use another tag or wait"; exit 6
    fi
    rm -rf "$LOCK"; mkdir "$LOCK" || { echo "TAG BUSY: tag $TAG could not be locked"; exit 6; }
  fi
  echo $$ > "$LOCK/pid"; echo "$WT" > "$LOCK/worktree"
  trap 'rm -rf "$LOCK"' EXIT
fi
git fetch -q origin 2>/dev/null
# LANE_INT (Lead, 1 Dec): a branch stacked on an unsquashed int head (or on another lane's branch) names its own base,
# e.g. LANE_INT=origin/refactor/4396-template-field-rows; it is the STALE check's base and the diff base (prematch, analyze, map)
INT=${LANE_INT:-$(git for-each-ref --format='%(refname:short)' 'refs/remotes/origin/int/v2.2-r*' | sort -V | tail -1)}
git rev-parse -q --verify "$INT^{commit}" >/dev/null || { echo "BASE $INT does not resolve"; exit 3; }
# The base is pinned to a commit for the whole run (a7, 1 Dec, #4185: diffs against a moving ref NAME read a newer head's
# changes in reverse). Lead, 1 Dec: a GREEN counts on ANY commit of the current int branch after its bridge, so a branch
# is STALE only when it lacks origin/master (the last squash); it runs against its own merge-base with the int branch.
# LANE_INT names an exact base (a branch stacked on another lane's), which must be in the branch.
if [ -n "${LANE_INT:-}" ]; then
  BASE_SHA=$(git rev-parse "$INT^{commit}")
  git merge-base --is-ancestor "$BASE_SHA" HEAD || { echo "STALE: merge $INT first"; exit 3; }
  how="LANE_INT"
else
  git merge-base --is-ancestor origin/master HEAD || { echo "STALE: merge origin/master first (the last squash, $(git rev-parse --short=9 origin/master))"; exit 3; }
  BASE_SHA=$(git merge-base HEAD "$INT")
  how="merge-base with $INT at $(git rev-parse --short=9 "$INT")"
  # an int branch not yet bridged onto the last squash: the branch's own master is the base
  if ! git merge-base --is-ancestor origin/master "$BASE_SHA"; then
    BASE_SHA=$(git rev-parse "origin/master^{commit}"); how="origin/master ($INT is not bridged onto it)"
  fi
fi
echo "BASE $INT ($(git rev-parse --short=9 "$BASE_SHA"), $how)${LANE_FROM:+ [FROM $FROM]}${LANE_DRY:+ [DRY]}"
INT=$BASE_SHA
if [ -n "$(git status --porcelain)" ]; then
  # Lead, 1 Dec (lane C: a filtered build_runner deleted 226 generated files without --delete-conflicting-outputs)
  gone=$(git ls-files -d | grep -cE '\.(g|freezed)\.dart$')
  [ "$gone" = 0 ] || echo "DELETED GENERATED FILES: $gone tracked *.g.dart/*.freezed.dart are gone from the tree; restore them: git ls-files -d -z | xargs -0 git checkout HEAD --"
  echo "UNCOMMITTED changes: commit or discard first"; git status --short | head; exit 4
fi
HEADSHA=$(git rev-parse HEAD)
LINTOK=$S/${TAG}_fast_green   # the commit whose fast group (whole test/lint included) was last green for this tag

# guarded <name> <paths...>: one guarded run; its own exit and its "All tests passed" line are the verdict (Lead, 30 Nov)
guarded() {
  local name=$1; shift
  # the JSON report is this run's own (pid in the name): a check never reads another run's report
  local log=$S/${TAG}_${name}.log json=$S/${TAG}_${name}_$$.json
  if [ "$DRY" = 1 ]; then echo "DRY $name would run:"; printf '  %s\n' "$@"; return 0; fi
  rm -f "$json"
  # shellcheck disable=SC2068
  $GUARD --file-reporter "json:$json" $@ >"$log" 2>&1; local rc=$?; echo "EXIT=$rc" >>"$log"
  if [ $rc -ne 0 ] || ! grep -q "All tests passed" "$log"; then
    echo "LANE RED ($name): EXIT=$rc (log $log)"; sed -n '/Failing tests:/,$p' "$log" | head -40
    exit $(( rc == 0 ? 8 : rc ))
  fi
  # Lead, 1 Dec: every path given must have run, or the step is red -- a GREEN never hides a path that did not run.
  # Counted from flutter's JSON file report (a test started in a suite under the path), not from the console: the compact
  # reporter does not print a line for every test of files run side by side (a7's experiment on #3732's head, 1 Dec:
  # a file with 8 passing tests printed no console line in a mixed list; its 8 tests are in the JSON report).
  local verdict
  verdict=$(python3 - "$json" "$PWD" "$@" <<'PY'
import json, os, sys
report, root, paths = sys.argv[1], sys.argv[2], [p for p in sys.argv[3:] if not p.startswith('-')]
suites, ran = {}, set()
try:
    for line in open(report, encoding='utf-8'):
        e = json.loads(line)
        if e.get('type') == 'suite': suites[e['suite']['id']] = os.path.normpath(os.path.join(root, e['suite']['path']))
        elif e.get('type') == 'testStart' and not e['test'].get('name', '').startswith('loading '):
            ran.add(suites.get(e['test']['suiteID'], ''))
except OSError:
    pass
missing = []
for p in paths:
    full = os.path.normpath(os.path.join(root, p))
    if not any(s == full or s.startswith(full + os.sep) for s in ran): missing.append(p)
print(f'{len(paths) - len(missing)} {len(paths)} ' + ' '.join(missing))
PY
)
  # shellcheck disable=SC2086
  set -- $verdict
  echo "$name paths run: $1 of $2"
  if [ "$1" != "$2" ]; then
    shift 2
    echo "LANE RED ($name): a path passed to the run started no test (JSON report $json):"; printf '  did not run: %s\n' "$@"; exit 9
  fi
  echo "$name: green"
}

# ---- tools ---------------------------------------------------------------------------------------------------------------
if runs tools && [ "$DRY" = 1 ]; then echo "DRY tools would run: recorder_vocabulary, code_health, file_length, l10n_audit, build_instance, build_arb, analyze of the changed Dart files, and dead_code + dependency_map when a providers file changed, migration_review_classes when lib/ or migrations changed"
elif runs tools; then
# Lead, 1 Dec (#4168 leaf 2: three reruns, each stopped at the first lock-free red): every lock-free check runs and
# every red is listed together; the lane stops once, at the end of this step, before anything is queued.
reds=""
red() { echo "RED (no lock): $1"; reds="$reds|$1"; }
vocab="lib/features/task_recorder/domain/ui_vocabulary.g.dart lib/features/task_recorder/presentation/ui_labels.g.dart"
if dart run tool/recorder_vocabulary.dart >/dev/null 2>&1; then
  # shellcheck disable=SC2086
  git diff --exit-code --stat -- $vocab || red "the recorder vocabulary generator changed its output: commit it"
else red "dart run tool/recorder_vocabulary.dart"; fi
dart run tool/code_health.dart --check >$S/${TAG}_health.log 2>&1 || { red "code_health (function length, route lists)"; grep -E "NEW over|over the length|WORSE|GONE|failure" $S/${TAG}_health.log | head -6; }
# the file_length budgets of THIS tree, from tool/code_health_budgets.dart (the call test/lint/file_length_test.dart makes), no lock
sed "s#file://WT#file://$PWD#" $T/budget_check.dart.tmpl > $S/${TAG}_budget_check.dart
dart run $S/${TAG}_budget_check.dart || red "file_length"
dart run tool/l10n_audit.dart >/dev/null 2>&1 || red "dart run tool/l10n_audit.dart"
# #4168 leaf 2 (1 Dec): a migration changed after its bundle; instance_bundle_test found it only in the guarded lint
dart run tool/build_instance.dart >/dev/null 2>&1 || red "dart run tool/build_instance.dart"
others=$(git status --porcelain -- . ':!lib/features/task_recorder/domain/ui_vocabulary.g.dart' ':!lib/features/task_recorder/presentation/ui_labels.g.dart')
[ -z "$others" ] || { red "a generator changed other files: commit them"; echo "$others" | head; }
# ARB (Lead, 1 Dec: #4173 leaf 1 wrote its keys straight into app_*.arb; build_arb dropped them in r36): the ARB files are
# what build_arb makes of lib/l10n/_fragments, key for key -- a key only in app_*.arb is red, naming it
arbout=$(mktemp -d "$S/${TAG}_arb.XXXX")
dart run tool/build_arb.dart --out "$arbout" >/dev/null 2>&1 || red "build_arb failed"
arbdiff=$(python3 - "$arbout" <<'PY'
import glob, json, os, sys
out = []
for built in sorted(glob.glob(os.path.join(sys.argv[1], 'app_*.arb'))):
    name = os.path.basename(built)
    have = json.load(open(os.path.join('lib/l10n', name), encoding='utf-8'))
    made = json.load(open(built, encoding='utf-8'))
    out += [f'{name}: {k} is in app_*.arb but in no fragment' for k in sorted(set(have) - set(made))]
    out += [f'{name}: {k} is in a fragment but not in app_*.arb (run build_arb)' for k in sorted(set(made) - set(have))]
    out += [f'{name}: {k} differs from its fragment' for k in sorted(set(have) & set(made)) if have[k] != made[k]]
print('\n'.join(out))
PY
)
rm -rf "$arbout"
[ -z "$arbdiff" ] || { red "lib/l10n/app_*.arb is not what build_arb makes of the fragments -- put new keys in lib/l10n/_fragments (x5), then dart run tool/build_arb.dart"; echo "$arbdiff" | head -20; }
files=$(git diff "$INT" --name-only --diff-filter=AM -- 'lib/*.dart' 'test/*.dart' | tr '\n' ' ')
# an empty list would analyze the WHOLE repo (~1.5 GB, and unresolved packages read as red): a branch with no Dart change skips it
if [ -n "${files// /}" ]; then
  # shellcheck disable=SC2086
  dart analyze --fatal-infos $files >$S/${TAG}_analyze.log 2>&1 || { red "analyze"; tail -8 $S/${TAG}_analyze.log; }
else echo "analyze: no Dart file changed"; fi
# Lead, 1 Dec (#4404 (a): a removed provider left its Supabase class test-only and the map one read short, found only in
# the guarded lint): a changed providers file runs dead_code and dependency_map alone here, before anything is queued
if git diff "$INT" --name-only -- 'lib/*/providers/*' 'lib/**/providers/*' | grep -q .; then
  $GUARD test/lint/dead_code_test.dart test/lint/dependency_map_test.dart >$S/${TAG}_provpre.log 2>&1
  grep -q "All tests passed" $S/${TAG}_provpre.log || { red "a providers file changed: dead_code_test or dependency_map_test (log $S/${TAG}_provpre.log)"; sed -n '/Failing tests:/,$p' $S/${TAG}_provpre.log | head -6; }
fi
# Lead, 1 Dec (#4185 leaf 1: a restatement's share line missing, found only in the guarded lint): a change under lib/ or
# supabase/migrations runs migration_review_classes_test alone here (seconds), before anything is queued
if git diff "$INT" --name-only -- lib supabase/migrations | grep -q .; then
  $GUARD test/lint/migration_review_classes_test.dart >$S/${TAG}_review.log 2>&1
  grep -q "All tests passed" $S/${TAG}_review.log || { red "migration_review_classes_test (a restatement's RESTATE or share line, TIME, AUDIENCE; dart run tool/migration_share.dart prints the share line) (log $S/${TAG}_review.log)"; grep -A4 "\[E\]" $S/${TAG}_review.log | grep -E "Actual|'" | head -4; }
fi
# Lead, 1 Dec (lane C, the same filtered build): the branch never deletes a generated file whose source is still there
delgen=$(git diff "$INT" --name-only --diff-filter=D -- '*.g.dart' '*.freezed.dart' | while read -r g; do
  src=$(echo "$g" | sed -E 's/\.(g|freezed)\.dart$/.dart/'); [ -f "$src" ] && echo "$g"; done)
if [ -n "$delgen" ]; then
  red "the branch deletes $(echo "$delgen" | wc -l | tr -d ' ') generated file(s) whose source still exists: restore them from $INT (git checkout $INT -- <file>), then commit"
  echo "$delgen" | head -20 | sed 's/^/  deleted: /'
fi
[ -z "$reds" ] || { echo "LANE RED (tools), all at once:"; echo "$reds" | tr '|' '\n' | sed '/^$/d; s/^/  /'; echo "resume after the fix: LANE_FROM=tools"; exit 5; }
echo "tools: green"
fi
# pgTAP a changed migration may break by changing a refusal (pgtap_hits.py): listed for a rolled-back run on dev in the branch's own
# chain before READY. Listed, not run: pgTAP runs on dev, not in the test lanes.
hits=$(python3 $T/pgtap_hits.py "$INT")
[ -n "$hits" ] && { echo "pgTAP TO RUN ON DEV (a changed migration's refusals or guarded columns appear in them):"; printf '  %s\n' $hits; }

# ---- fast ----------------------------------------------------------------------------------------------------------------
if runs fast; then
  # shellcheck disable=SC2086
  guarded fast $FAST
  [ "$DRY" = 1 ] || echo "$HEADSHA" > "$LINTOK"
fi

# ---- touched -------------------------------------------------------------------------------------------------------------
if runs touched; then
# what else this branch's changes are read by (prematch.py), outside the fast group
pre=$(python3 $T/prematch.py "$INT" | grep -vE '^test/(lint|i18n|parity)/|^test/features/task_recorder/')
# Lead, 1 Dec (batch 38: /settings/customer-links drew no bar, billingPartyLinkRepositoryProvider had no fake in the
# route sweep, desk_place_names_test 10 > 9): an added repository provider a routed page may read runs the place-name
# test (a route file itself maps to test/app/shell/ through lane_map.txt)
desk=test/app/shell/desk_place_names_test.dart
if git diff "$INT" -U0 -- 'lib/*.dart' ':!*.g.dart' | grep -qE '^\+.*\b[a-z][A-Za-z0-9_]*Repository(Provider[[:space:]]*=|[[:space:]]*\([[:space:]]*[A-Za-z0-9_]*Ref[[:space:]])'; then
  echo "repository provider added: $desk joins the run"; pre="$pre $desk"
fi
# lane_map.txt (Lead, 1 Dec): the tests each changed path adds; FAST means the fast group already covers it
changed=$S/${TAG}_changed.txt; git diff "$INT" --name-only > "$changed"
mapped=$(python3 - "$MAP" "$changed" <<'PY'
import os, subprocess, sys
rules = []
for line in open(sys.argv[1], encoding='utf-8'):
    line = line.split('#', 1)[0].split()
    if len(line) >= 2: rules.append((line[0], line[1:]))
out = []
for path in (p.strip() for p in open(sys.argv[2], encoding='utf-8')):
    for prefix, targets in rules:
        if not path.startswith(prefix): continue
        for t in targets:
            if t == 'FAST': continue
            if t == 'MENTIONS':
                stem = os.path.basename(path).rsplit('.', 1)[0]
                if not stem: continue
                found = subprocess.run(['git', 'grep', '-l', '-w', '-F', stem, '--', 'test/*_test.dart'],
                                       capture_output=True, text=True).stdout.split()
                out += found
            else:
                out.append(t)
seen = set()
for t in out:
    if t not in seen: seen.add(t); print(t)
PY
)
[ -n "$mapped" ] && { echo "lane_map.txt adds:"; printf '  %s\n' $mapped; }
EXTRA="test/app/route_outcomes_golden_test.dart test/core/demo/demo_master_data_counts_test.dart test/features/workspace/features_screen_test.dart"
# only test paths enter the run (Lead, 30 Nov, #4433: 30 docs/assets files as "touched" were compiled as tests, 40 min, guard kill);
# a path inside the fast group is left out (it ran there); a folder goes in whole (Lead, 1 Dec: [ -f ] dropped it silently)
present=""; seen=" "
for f in $EXTRA $pre $mapped $(cat "$TOUCHED"); do
  case "$f" in test/*_test.dart|test/*/) ;; test/*) [ -d "$f" ] || { echo "not a test path, left out: $f"; continue; } ;; *) echo "not a test path, left out: $f"; continue ;; esac
  case "$f" in test/lint/*|test/i18n/*|test/parity/*|test/features/task_recorder/*) continue ;; esac
  case "$seen" in *" $f "*) continue ;; esac; seen="$seen$f "
  if [ -e "$f" ]; then present="$present $f"; else echo "touched path not found, left out: $f"; fi
done
# a file inside a folder that is also in the run is dropped (it would run twice)
# shellcheck disable=SC2086
present=$(python3 -c 'import sys; a=sys.argv[1:]; d=[x for x in a if x.endswith("/")]; print(" ".join(x for x in a if not any(x!=y and x.startswith(y) for y in d)))' $present)
if [ -n "${present// /}" ]; then
  # shellcheck disable=SC2086
  guarded touched $present
else echo "touched: no test outside the fast group"; fi
fi

# ---- final ---------------------------------------------------------------------------------------------------------------
# the whole lint again only when lib/ or test/ changed after the last green fast group of this tag (a resumed run)
last=$(cat "$LINTOK" 2>/dev/null || true)
if [ "$DRY" = 1 ]; then echo "DRY final: last green fast group of $TAG = ${last:-none}"
elif [ "$last" != "$HEADSHA" ]; then
  if [ -z "$last" ] || ! git cat-file -e "$last^{commit}" 2>/dev/null || ! git diff --quiet "$last" HEAD -- lib test; then
    echo "final: lib/ or test/ changed after the last green fast group (${last:-none}): the whole test/lint again"
    guarded final test/lint
    echo "$HEADSHA" > "$LINTOK"
  else echo "final: no lib/ or test/ change since the green fast group at ${last:0:9}"; fi
fi
[ "$DRY" = 1 ] && { echo "DRY done"; exit 0; }
echo "LANE GREEN $(git rev-parse --short=9 HEAD)"
