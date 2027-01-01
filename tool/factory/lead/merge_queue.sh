#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# 14 Dec: one instance only. Two daemons (after a double restart) raced the same merges: a duplicate run, a merged item left BLOCKED
_pf=~/.claude/lead-tools/merge_queue.pid
if [ -f "$_pf" ] && kill -0 "$(cat "$_pf")" 2>/dev/null && [ "$(cat "$_pf")" != $$ ]; then echo "merge_queue already running (pid $(cat "$_pf"))"; exit 0; fi
echo $$ > "$_pf"
# merge_queue.sh:
# Replaces the READY message → Lead verifies → merge_item round trip, which cost a Lead turn and a wait per item.
#
# A lane signals READY by pushing the item's exact sha to refs/ready/<name> right after dispatching quality.yml on it:
#     git push origin <sha>:refs/ready/<name>          (<name> = the branch name, slashes allowed)
# and moves on at once. Every POLL seconds this queue, per ready ref:
#   * a quality.yml run on that sha is still going           → wait;
#   * a run on that sha concluded success                    → merge_item.sh into the newest int, then
#                                                              refs/ready/<name> → refs/merged/<name>;
#   * the newest run on that sha failed (or none in 3 h)     → refs/ready/<name> → refs/blocked/<name>;
#   * the item adds a migration whose number is not int's latest + 1 → refs/blocked/<name> (the lane waits or renumbers);
#   * merge_item stops (a conflict it can't resolve)          → refs/blocked/<name>.
# Each outcome is one line in $LOG (lanes on this machine read it; b5 reads refs/merged|blocked with ls-remote).
# After a merge that touches a ratchet or a lint (test/lint, CODE_HEALTH*, growth markers, baselines) or adds a migration,
# quality.yml is dispatched on the int head (at most one such run in flight), so a merge interaction shows within one run.
# refs/merged/* are pruned once their sha is in a merged batch (after_merge deletes the int branch; we prune by age 2 d).
set -u
S=${LEAD_TOOLS:-$HOME/.claude/lead-tools}
LOG=$S/merge_queue.log
# Arithmetic on migration numbers goes through num10: a name in place of a number is logged, not fatal.
. "$S/num10.sh"
POLL=${POLL:-90}
cd "${FACTORY_ROOT:-$HOME/orgcowrk}" || exit 2
log() { echo "$(date '+%m-%d %H:%M') $*" | tee -a "$LOG"; }
# ── Trains (Lead 11 Dec): CI is capped at ~20 concurrent jobs and one quality run uses 11, so one run per item
# cannot keep up with four lanes. A ready item WITHOUT its own quality run joins a train: int head + up to
# TRAIN_MAX items merged together, ONE quality run. Green → every member counts as green (then merged one by one
# below, exactly as before). Red → each member gets its own run on check/<name> (the old path) to find the culprit.
# Items that already have their own run keep the old path.  $TRAINS: run_id \t branch \t name=sha,... \t state
# 25 Dec (Lead, fault fix): GitHub lists a started run seconds to a minute later. One look after 8 seconds missed it twice in a
# morning (train/025523, train/031139), and the same train was built again four minutes later. Now up to six looks.
new_run() { # $1 workflow file, $2 branch -> the id of its newest run, or nothing after 48 s
  local k id
  for k in 1 2 3 4 5 6; do
    sleep 8; id=$(gh run list --workflow "$1" --branch "$2" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null)
    [ -n "$id" ] && { echo "$id"; return; }
  done
}
TRAINS=$S/trains.tsv; touch "$TRAINS"; TRAIN_MAX=${TRAIN_MAX:-5}; TW=$S/train-wt
train_of() { grep -F "=$1" "$TRAINS" | awk -F'\t' '$4!="void"' | awk -F'\t' '$4=="green"{g=$0} {l=$0} END{if (g!="") print g; else if (l!="") print l}'; }   # 19 Dec: a green row wins (spec stack)   # the newest live train holding this sha (14 Dec: a void row written after a stacked green one hid it)
# gh prints no log with colours in it unless it is told to (since version 2.108); an older one does not know the option.
RAW=$(gh api --help 2>/dev/null | grep -o -e '--allow-escape-sequences' | head -1)
# ── Judge against int's red set: an item whose failures are ALL already failing on int's tip added
# no red, so it counts as green; only NEW failure ids block. int's set is measured once per int revision.
failing_ids() { # $1 run id → sorted unique failure ids: "test/x_test.dart: name", "db:<file>", or "job:<name>"
  local id=$1 j n ids
  gh run view "$id" --json jobs --jq '.jobs[]|select(.conclusion=="failure")|select(.name|test("report|aggregate|l10n gate")|not)|"\(.databaseId)\t\(.name)"' 2>/dev/null |
  while IFS=$'\t' read -r j n; do
    local jl leaks; jl=$(gh api "repos/fdittgen-png/deskilo/actions/jobs/$j/logs" $RAW 2>/dev/null | sed 's/^[^ ]* //')
    # 18 Dec (lane C): a test file the job reports as "BUNDLE LEAK: <file> (red in bundle …, green alone)" has the
    # lone run as its verdict: none of its bundled failures count (planner_projects/list_detail_route were counted)
    leaks=$(echo "$jl" | sed -nE 's#^BUNDLE LEAK: ([^ ]+_test\.dart) .*#\1#p' | sort -u)
    ids=$(echo "$jl" |
      grep -E '\(failed\)$|^supabase/tests/database/.*\(Wstat' | grep -v 'BUNDLE LEAK' |
      sed -E 's#build/test_bundles/[a-z0-9_]*\.dart: ##; s#.*deskilo/deskilo/##; s#^(supabase/tests/database/[^ ]+).*#db:\1#; s# \(failed\)$##; s#\.dart: #.dart #' | sort -u |
      while read -r l; do [ -n "$leaks" ] && echo "$leaks" | grep -qxF "${l%%_test.dart *}_test.dart" && continue; echo "$l"; done)
    [ -n "$ids" ] && echo "$ids" || echo "job:$n"
  done | grep -v '^##\[group\]' | sort -u
}
# 24 Dec (Lead, fault fix): what a failed run must answer for before it counts as int's own debt. A run that is red without a
# failure of a name (only its report failed, or GitHub gave no answer) left an empty list, and an empty list read as "nothing
# new". Such a run has a name of its own, which no debt covers. int_redset keeps failing_ids.
red_ids() { local x; x=$(failing_ids "$1"); echo "${x:-job:red without a named failure}"; }
int_redset() { # 13 Dec (CI policy): int's red set comes from the newest COMPLETED batch-PR run (milestone/*,
  # full, on int's content) or an int run; a full int run is dispatched only when neither exists for 3 h.
  local run f recent
  mkdir -p "$S/intred"
  run=$(gh run list --workflow quality.yml --limit 30 --json databaseId,conclusion,headSha,headBranch,status,createdAt \
        --jq '[.[]|select(.status=="completed" and (.conclusion=="success" or .conclusion=="failure") and ((.headBranch|startswith("milestone/v3-r")) or (.headBranch|startswith("int/v3-r"))))][0]|"\(.databaseId) \(.conclusion) \(.headSha) \(.createdAt)"' 2>/dev/null)
  recent=$(gh run list --workflow quality.yml --limit 30 --json headBranch,createdAt \
        --jq "[.[]|select((.headBranch|startswith(\"milestone/v3-r\")) or (.headBranch|startswith(\"int/v3-r\")))|select(.createdAt > \"$(date -u -v-3H +%Y-%m-%dT%H:%M:%SZ)\")]|length" 2>/dev/null || echo 1)
  if [ "${recent:-1}" = 0 ]; then
    local N; N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)
    gh workflow run quality.yml --ref "int/v3-r$N" >/dev/null 2>&1 && log "INT RED-SET: no batch or int run for 3 h; measuring int/v3-r$N"
  fi
  [ -z "$run" ] || [ "$run" = "null null null null" ] && { [ -f "$S/intred/latest.txt" ] && echo "$S/intred/latest.txt"; return; }
  set -- $run; f="$S/intred/$3.txt"
  if [ ! -f "$f" ]; then
    if [ "$2" = success ]; then : > "$f"; else failing_ids "$1" > "$f"; fi
    log "INT RED-SET ${3:0:10} (run $1): $(wc -l < "$f" | tr -d ' ') failing ids" >/dev/null
  fi
  cp "$f" "$S/intred/latest.txt"; echo "$f"
}
# 13 Dec: a conflict ONLY in generated files is not the lane's to fix: regenerate in the train
# (instance bundle, schema version = highest migration, recorder vocabulary). Anything else → 1 (the lane re-merges).
# 22 Dec (coordinator, fault fix): the .github files of an item that need the Lead's review: changed since the merge base
# AND different from int's head. A branch that carries an already merged CI change holds int's own content: nothing new
# to review (#5334 lost six minutes on it). Any git error counts as "needs review".
github_unreviewed() { # $1 = item sha, $2 = int head; prints the files
  local sha=$1 ih=$2 mb f
  mb=$(git merge-base "$sha" "$ih" 2>/dev/null) && [ -n "$mb" ] || { echo "(no merge base)"; return; }
  git diff --no-renames --name-only "$mb" "$sha" -- .github >/dev/null 2>&1 || { echo "(git diff failed)"; return; }
  git diff --no-renames --name-only -z "$mb" "$sha" -- .github 2>/dev/null | while IFS= read -r -d '' f; do
    git diff --quiet "$ih" "$sha" -- ":(top,literal)$f" 2>/dev/null || printf '%s\n' "$f"
  done
}
contract_resolve() { # $1 = worktree in a conflicted merge → 0 when the contract is merged and added
  local d f=assets/instance/contract.txt rc=1; d=$(mktemp -d "${TMPDIR:-/tmp}/contract.XXXX")
  git -C "$1" show ":2:$f" > "$d/o" 2>/dev/null && git -C "$1" show ":1:$f" > "$d/b" 2>/dev/null && git -C "$1" show ":3:$f" > "$d/t" 2>/dev/null     && python3 -I "$HOME/.claude/lane-tools/contract_merge.py" "$d/o" "$d/b" "$d/t" > "$d/m" 2>/dev/null && [ -s "$d/m" ]     && cp "$d/m" "$1/$f" && git -C "$1" add "$f" && rc=0
  rm -rf "$d"; return $rc
}
# 25 Dec (Lead, with the coordinator): the generators run inside the memory budget (gen_run.sh). No room is no verdict: the
# item stays READY and the next pass tries again; a generator that fails is named, it is no conflict.
GEN_WHY=$S/gen_why_train.txt
gen() { bash "$S/gen_run.sh" "$GEN_WHY" "$@"; }
. "$S/audit_refresh.sh"
no_room() { # $1 item name, $2 sha: one line per pass; the third pass in a row says so with a word wait_event.sh prints
  local k; k=$(awk -v i=" $1 ${2:0:10}" 'index($0," NO-ROOM" i ":"){n++; next} index($0,i) && /TRAIN|MERGED|BLOCKED|MERGE-RETRY/{n=0} END{print n+0}' "$LOG")
  log "NO-ROOM $1 ${2:0:10}: no room for the generators (pass $((k + 1)) in a row); stays READY, the next pass tries again"
  [ "$k" -lt 2 ] || log "MEMORY-AHEAD $1 ${2:0:10}: no room for the generators in $((k + 1)) passes in a row, something holds the memory"
}
regen_train_conflicts() { # $1 = worktree in a conflicted merge
  : > "$GEN_WHY"
  local w=$1 f gen="assets/instance/bundle.json lib/core/instance/schema_compatibility.dart lib/features/task_recorder/domain/ui_vocabulary.g.dart lib/features/task_recorder/presentation/ui_labels.g.dart" M
  # 14 Dec: the guide outputs (docs/wiki, assets/help, web/guide) are generated too, as in merge_item_regen.sh;
  # #3637 s3 was BLOCKED on web/guide/guide_index_*.js alone
  local guide=0 hb="" HBF=docs/design/CODE_HEALTH_BASELINE.json
  # 21 Dec (coordinator, fault fix): the surface manifest is generated too; two items that each add a surface always
  # conflict on its counts line. Rebuilt last, because it scans the merged lib.
  local surf=0 SMF=test/fixtures/surface_manifest.json
  # 21 Dec 21:1x (coordinator, fault fix): the dependency map is generated too, as in merge_item_regen.sh; #4352 (1260)
  # was left out of its stack on this file alone. merge_item_regen.sh's four line lists are hand-written: they stay out.
  local bound=0 ABF=docs/design/APPLICATION_BOUNDARIES.md
  # 25 Dec (Lead, with the coordinator): the audit of fixed texts names lines of other files (audit_refresh.sh)
  local audit=0; audit_needs "$w" HEAD MERGE_HEAD && audit=1
  for f in $(git -C "$w" diff --name-only --diff-filter=U); do case " $gen " in *" $f "*) continue ;; esac
    # 22 Dec (coordinator, fault fix): neighbouring lines of different functions in the contract are no conflict;
    # contract_merge.py refuses when both sides changed the same one. build_instance below puts it into the bundle.
    [ "$f" = assets/instance/contract.txt ] && { contract_resolve "$w" && continue; return 1; }
    [ "$f" = "$SMF" ] && { surf=1; continue; }
    [ "$f" = "$ABF" ] && { bound=1; continue; }
    [ "$f" = "$AUDIT" ] && { audit=1; continue; }
    # 18 Dec: the code-health ratchet is regenerated as in merge_item_regen.sh (#4795 r6 blocked on it alone)
    [ "$f" = "$HBF" ] && { hb=$(mktemp -d "${TMPDIR:-/tmp}/trainhealth.XXXX"); git -C "$w" show ":2:$f" > "$hb/ours.json"; git -C "$w" show ":3:$f" > "$hb/theirs.json"; continue; }
    case "$f" in docs/wiki/*|assets/help/*|web/guide/*.html|web/guide/*.js) guide=1 ;; *) return 1 ;; esac; done
  for f in $(git -C "$w" diff --name-only --diff-filter=U); do git -C "$w" checkout -q --ours "$f"; done
  if [ $bound = 1 ]; then
    ( cd "$w" && gen dart run tool/dependency_map.dart >/dev/null 2>&1 ) || return 1
    git -C "$w" add "$ABF"
  fi
  if [ -n "$hb" ]; then
    python3 "$S/baseline_merge.py" max "$hb/ours.json" "$hb/theirs.json" > "$w/$HBF" || return 1
    ( cd "$w" && gen dart run tool/code_health.dart --baseline >/dev/null 2>&1 ) || return 1
    python3 "$S/baseline_merge.py" strip "$hb/ours.json" "$hb/theirs.json" "$w/$HBF" || return 1
    python3 "$S/baseline_merge.py" verify "$hb/ours.json" "$hb/theirs.json" "$w/$HBF" > "$S/train_health_rise.txt" || { log "TRAIN health ratchet would rise: $(head -2 "$S/train_health_rise.txt" | tr '\n' ' ')"; return 1; }
    f=$(cd "$w" && gen dart run tool/code_health.dart --check 2>&1); echo "$f" | grep -q 'ratchet holds' || return 1
    git -C "$w" add "$HBF"
  fi
  if [ $guide = 1 ]; then
    ( cd "$w" && gen dart run tool/build_user_guide.dart && gen dart run tool/build_help.dart && gen dart run tool/build_guide_site.dart ) >/dev/null 2>&1 || return 1
    git -C "$w" add -A docs/wiki assets/help web/guide
  fi
  M=$(ls "$w/supabase/migrations" | grep -oE '^[0-9]+' | sort -n | tail -1 | sed 's/^0*//')
  sed -i '' -E "s/^const int requiredSchemaVersion = [0-9]+;/const int requiredSchemaVersion = $M;/" "$w/lib/core/instance/schema_compatibility.dart"
  ( cd "$w" && gen dart run tool/build_instance.dart >/dev/null 2>&1 && gen dart run tool/recorder_vocabulary.dart >/dev/null 2>&1 ) || return 1
  if [ $surf = 1 ]; then
    ( cd "$w" && gen dart run tool/build_surface_manifest.dart >/dev/null 2>&1 && gen dart run tool/build_surface_manifest.dart --check >/dev/null 2>&1 ) || return 1
    git -C "$w" add "$SMF"
  fi
  [ $audit = 0 ] || audit_build "$w" || return 1
  git -C "$w" checkout -q pubspec.lock 2>/dev/null
  git -C "$w" add assets/instance/bundle.json lib/core/instance/schema_compatibility.dart lib/features/task_recorder/domain/ui_vocabulary.g.dart lib/features/task_recorder/presentation/ui_labels.g.dart \
    && git -C "$w" commit -q --no-edit >/dev/null 2>&1
}
# 13 Dec (tightening, after slice 4 re-broke fixed reds): the reds an item may carry = int's newest set plus the
# set measured at the item's base (the newest measured int commit that is an ancestor of merge-base(item, int)) — never a
# 12 h union, which hid reds int had FIXED and the item brought back.
base_redset() { # $1 = item sha → path of the allowed set
  local sha=$1 N I mb f c best="" out="$S/intred/base_$1.txt"
  N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1); I=$(git rev-parse "origin/int/v3-r$N" 2>/dev/null)
  mb=$(git merge-base "$sha" "$I" 2>/dev/null)
  for f in $(ls -t "$S"/intred/[0-9a-f]*.txt 2>/dev/null); do c=$(basename "$f" .txt)
    git merge-base --is-ancestor "$c" "$mb" 2>/dev/null && { best=$f; break; }; done
  # 18 Dec: intred/extra_debt.txt = int debt named by the coordinator (the 12 clock-dependent tests since UTC
  # Saturday); emptied when both clock fixes are in int
  cat "$S/intred/latest.txt" ${best:+"$best"} "$S/intred/extra_debt.txt" 2>/dev/null > "$out"
  # 13 Dec: an item whose migration sits above int's next number fails project_scale only because of the gap
  local latest mine m
  latest=$(git ls-tree --name-only "$I" supabase/migrations/ | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n | tail -1)
  # 19 Dec: a gap anywhere counts, not only below the lowest number (4b/BK1 stacked on BK2's 1203 lack 1204/1205)
  mine=$(git diff --name-only --diff-filter=A "$mb" "$sha" -- 'supabase/migrations/*.sql' | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n)
  local exp=$(( $(num10 "$latest" gap_latest || echo -1) + 1 )) gap=0
  for m in $mine; do [ "$(num10 "$m" gap_mine || echo -1)" -lt "$exp" ] && continue; [ "$(num10 "$m" gap_mine || echo -1)" = "$exp" ] && exp=$((exp+1)) || { gap=1; break; }; done
  [ $gap = 1 ] && \
    echo "test/tool/project_scale_test.dart the migrations measure agrees with the schema version the app needs" >> "$out"
  sort -u -o "$out" "$out"; echo "$out"
}
held() { # $1 = item name → 0 when a line of HOLD_ITEMS is a prefix of it
  local h; [ -s "$S/HOLD_ITEMS" ] || return 1
  while read -r h; do [ -n "$h" ] && case "$1" in "$h"*) return 0 ;; esac; done < "$S/HOLD_ITEMS"; return 1
}
edge_lint_fails() { # $1 worktree after merging item $2 at $3 → 0 when the item touches supabase/functions and deno lint fails
  command -v deno >/dev/null || return 1
  git -C "$1" diff --name-only HEAD~1 HEAD -- supabase/functions | grep -q . || return 1
  (cd "$1" && deno lint supabase/functions >/dev/null 2>&1) && return 1 || return 0
}
touches_db() { # $1 sha → 0 when its change against int touches migrations or database tests
  local N I; N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1); I=$(git rev-parse "origin/int/v3-r$N" 2>/dev/null)
  [ -n "$(git diff --name-only "$(git merge-base "$I" "$1" 2>/dev/null)" "$1" -- supabase/migrations supabase/tests 2>/dev/null | head -1)" ]
}
compose_train() { # 13 Dec: a database item runs alone (number order is the train_order); others up to TRAIN_MAX
  local first c out="" k=0; first=$(head -1 "$S/train_order")
  [ -z "$first" ] && return
  if [ -s "$S/PRIORITY_ITEMS" ] && echo "${first%%=*}" | grep -qE -f "$S/PRIORITY_ITEMS"; then echo "$first"; return; fi   # alone
  # 14 Dec: the database item runs alone AND the non-database items get their own train in the same tick
  # (one line per train); before, fix/4812 waited 35 min behind the database chain
  touches_db "${first#*=}" && echo "$first"
  while read -r c; do touches_db "${c#*=}" && continue; out="$out $c"; k=$((k+1)); [ "$k" -ge "$TRAIN_MAX" ] && break; done < "$S/train_order"
  [ -n "$out" ] && echo $out
}
gap_retrain_ok() { # $1 item sha, $2 failed run → 0 when the run failed only on project_scale (+ base reds), its tree
  # had a hole in its migration numbers, and int has closed that gap since (19 Dec, coordinator 09:4x: rc2 04:37 and
  # 4b 05:46/07:24 each needed a rebuild only to get a new sha). The caller re-trains the item instead of blocking it.
  local ids rest head nums n prev="" hole=0 ps="test/tool/project_scale_test.dart"
  ids=$(failing_ids "$2"); echo "$ids" | grep -qF "$ps" || return 1
  rest=$(echo "$ids" | grep -vF "$ps" | sed '/^$/d' | sort -u)
  base_redset "$1" >/dev/null
  [ -z "$(comm -23 <(echo "$rest" | sed '/^$/d') <(sort -u "$S/intred/base_$1.txt"))" ] || return 1
  head=$(gh run view "$2" --json headSha --jq .headSha 2>/dev/null); [ -n "$head" ] || return 1
  git cat-file -e "$head" 2>/dev/null || git fetch -q origin "$head" 2>/dev/null || return 1
  nums=$(git ls-tree --name-only "$head" supabase/migrations/ | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n | uniq | tail -12)
  for n in $nums; do [ -n "$prev" ] && [ "$(num10 "$n" hole_n || echo -1)" -gt "$(( $(num10 "$prev" hole_prev || echo -1) + 1 ))" ] && hole=1; prev=$n; done
  [ $hole = 1 ] || return 1
  grep -qF "$ps" "$S/intred/base_$1.txt" && return 1   # the gap is still open: keep waiting, nothing to re-train
  return 0
}
gap_retrain_do() { # $1 name, $2 sha, $3 run: ignore that run once and void its red train rows, so the next train decides
  echo "$2 $3" >> "$S/requeue_ignored.txt"
  awk -F'\t' -v OFS='\t' -v s="=$2" 'index($3,s) && $4=="red" {$4="void"} 1' "$TRAINS" > "$TRAINS.rq" && mv "$TRAINS.rq" "$TRAINS"
  log "GAP-RETRAIN $1 ${2:0:10}: run $3 failed only on project_scale (+ base reds) while its numbers had a gap, now closed; the next train decides"
  printf '%s\t%s\t%s\tqueue\tgap-era project_scale verdict re-trained automatically\tmachinery (auto re-train)\t0\n' "$(date '+%m-%d %H:%M')" "$3" "$1" >> "$S/red_ledger.tsv"
}
item_migs() { # $1 sha → its added migration numbers (vs its merge-base with the newest int), space separated
  local N I mb; N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1); I=$(git rev-parse "origin/int/v3-r$N" 2>/dev/null)
  mb=$(git merge-base "$1" "$I" 2>/dev/null)
  # 14 Dec: a file int already has under the same name is not the item's own (a stale base made #4352's 1184 count for B4)
  git diff --name-only --diff-filter=A "$mb" "$1" -- 'supabase/migrations/*.sql' 2>/dev/null \
    | while read -r f; do git cat-file -e "$I:$f" 2>/dev/null || echo "$f"; done | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n | tr '\n' ' '
}
int_next_mig() { # → int's highest migration + 1
  local N latest; N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)
  latest=$(git ls-tree --name-only "origin/int/v3-r$N" supabase/migrations/ | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n | tail -1)
  echo $(( $(num10 "$latest" int_next || echo -1) + 1 ))
}
# 21 Dec 22:0x (fault fix): an item built on a waiting lower item brings that item's number too. #5416 (1260 + 1263) counted
# as next through 1260 and got a quality run on a tree without 1261 and 1262, which can only end red.
fits_next() { # $1 next free number, $2.. an item's numbers, ascending → the number after it; 1 = a hole, 2 = nothing new
  local w=$1 first=$1 m; shift
  for m in "$@"; do m=$(num10 "$m" fits_next || echo -1); [ "$m" -gt "$w" ] && return 1; [ "$m" -eq "$w" ] && w=$((w+1)); done
  [ "$w" -gt "$first" ] || return 2
  echo "$w"
}
mig_ahead() { # $1 sha → 0 when its new migrations do not continue int's numbers without a hole
  local m; m=$(item_migs "$1"); [ -n "${m// /}" ] || return 1
  fits_next "$(int_next_mig)" $m >/dev/null; [ $? = 1 ]
}
renumber_only() { # $1 name, $2 new sha → 0 when an earlier GREEN sha of the item differs ONLY by its migration number
  # (13 Dec): proven mechanically — every file the new item changes equals the old sha's file with OLD→NEW applied
  local name=$1 new=$2 old o n f of N I mb
  old=$(grep -E "(TRAIN GREEN .*$name=|GREEN-ON-DEBT $name )" "$LOG" | tail -1 | grep -oE "$name=[0-9a-f]{40}|$name [0-9a-f]{10}" | grep -oE '[0-9a-f]{10,40}$')
  [ -n "$old" ] && old=$(git rev-parse -q --verify "$old^{commit}" 2>/dev/null) || return 1
  [ "$old" = "$new" ] && return 1
  o=$(item_migs "$old" | awk '{print $1}'); n=$(item_migs "$new" | awk '{print $1}')
  [ -n "$o" ] && [ -n "$n" ] && [ "$o" != "$n" ] || return 1
  N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1); I=$(git rev-parse "origin/int/v3-r$N"); mb=$(git merge-base "$new" "$I")
  for f in $(git diff --name-only "$mb" "$new"); do
    of=${f//$n/$o}
    [ "$(git show "$old:$of" 2>/dev/null | sed "s/$o/$n/g" | git hash-object --stdin)" = "$(git show "$new:$f" 2>/dev/null | git hash-object --stdin)" ] || return 1
  done
  log "RENUMBER-ONLY $name ${new:0:10}: equals green ${old:0:10} with $o→$n in every changed file"
}
pre_lint_fails() { # REMOVED 13 Dec (3 more SKIPs in a row → drop it; the shared test lock is busy most of the time)
  return 1
}
pre_lint_fails_disabled() { # $1 worktree after merging item $2 at $3 → 0 when a prematch-selected lint is red (13 Dec)
  # Bounds: only test/lint files prematch picks for the item's diff, one guarded run, 2 min cap; a timeout or any
  # tooling trouble never blocks (returns 1 and CI decides as before). Logged PRE-LINT GREEN/RED/SKIP.
  local w=$1 n=$2 s=$3 files out rc
  : > "$S/prelint_red.txt"
  files=$(cd "$w" && python3 ~/.claude/lane-tools/prematch.py HEAD~1 2>/dev/null | tr ' ' '\n' | grep '^test/lint/.*_test\.dart$' | sort -u | tr '\n' ' ')
  [ -z "$files" ] && return 1
  # 13 Dec: never wait for the shared test lock: if the lock this run would take is held, skip at once
  local nf ld hp; nf=$(echo $files | wc -w | tr -d ' ')
  if [ "$nf" -le 5 ]; then ld=/tmp/deskilo-guarded-small.lock; else ld=/tmp/deskilo-guarded-test.lock; fi
  hp=$(cat "$ld/pid" 2>/dev/null)
  if [ -d "$ld" ] && [ -n "$hp" ] && kill -0 "$hp" 2>/dev/null; then log "PRE-LINT SKIP $n ${s:0:10}: lock busy ($(basename $ld)); CI decides"; return 1; fi
  # a wall-clock cap that includes the guard's lock wait: kill the run after 120 s (13 Dec: the guard's own cap
  # excludes its wait for the shared test lock, and a 5-min wait stalled the queue)
  ( cd "$w" && GUARD_MAX_SECONDS=120 ~/.claude/hooks/guarded-flutter-test.sh $files > "$S/prelint_out.txt" 2>&1; echo $? > "$S/prelint_rc.txt" ) &
  local pl=$! t=0; rm -f "$S/prelint_rc.txt"
  while kill -0 $pl 2>/dev/null && [ $t -lt 120 ]; do sleep 5; t=$((t+5)); done
  if kill -0 $pl 2>/dev/null; then pkill -P $pl 2>/dev/null; kill $pl 2>/dev/null; pkill -f "guarded-flutter-test.sh $(echo $files | cut -d' ' -f1)" 2>/dev/null
    log "PRE-LINT SKIP $n ${s:0:10}: 120 s wall cap (lock wait or slow run; CI decides)"; return 1; fi
  out=$(cat "$S/prelint_out.txt" 2>/dev/null); rc=$(cat "$S/prelint_rc.txt" 2>/dev/null || echo 1)
  if [ $rc = 0 ]; then log "PRE-LINT GREEN $n ${s:0:10}: $(echo $files | wc -w | tr -d ' ') lint files"; return 1; fi
  if echo "$out" | grep -q "GUARD:"; then log "PRE-LINT SKIP $n ${s:0:10}: timeout or guard stop (CI decides)"; return 1; fi
  echo "$out" | grep -oE 'test/lint/[a-z_]+_test\.dart' | sort -u > "$S/prelint_red.txt"
  [ -s "$S/prelint_red.txt" ] || { log "PRE-LINT SKIP $n ${s:0:10}: red without a named lint (CI decides)"; return 1; }
  return 0
}
infra_failure() { # $1 run id → 0 when a failed job died in setup before any test ran (13 Dec), or one hit its time limit
  local j
  # 21 Dec 22:3x (coordinator, fault fix): a job stopped by its own time limit ends "cancelled", and only the two jobs that sum
  # up the others then say "failure" (50983146103: a hung browser). Nothing failed, so the run is repeated, not red.
  [ "$(gh run view "$1" --json jobs --jq '([.jobs[]|select(.conclusion=="cancelled")]|length>0) and ([.jobs[]|select(.conclusion=="failure")|.name]|(length>0 and all(.[]; .=="analyze · l10n gate · test · coverage" or .=="quality · report")))' 2>/dev/null)" = true ] && return 0
  for j in $(gh run view "$1" --json jobs --jq '.jobs[]|select(.conclusion=="failure")|.databaseId' 2>/dev/null); do
    # Lines in the cyan ANSI colour are the step scripts GitHub prints before running them; the database job
    # prints its own retry loop, which names these very errors, so every red db-preview counted as infra.
    gh api "repos/{owner}/{repo}/actions/jobs/$j/logs" $RAW 2>/dev/null | grep -v $'\e\\[36;1m' | grep -qE "failed to set up container networking|address already in use|pg_prove could not be installed|failed to start docker container|The runner has received a shutdown signal|lost communication with the server|Could not resolve host|Unable to download artifact|rate limit exceeded|No space left on device" && return 0
  done
  return 1
}
infra_retry() { # $1 run id, $2 train branch → 0 when it re-ran the failed jobs (only once per run)
  grep -qx "$1" "$S/infra_retried.txt" 2>/dev/null && return 1
  infra_failure "$1" || return 1
  gh run rerun "$1" --failed >/dev/null 2>&1 || return 1
  echo "$1" >> "$S/infra_retried.txt"; log "INFRA RETRY $2 run $1: a setup step failed before any test ran, or a job hit its time limit; failed jobs re-run once"
  printf '%s\t%s\t%s\t-\tsetup step failed before tests (auto re-run)\tflake or infra\t0\n' "$(date '+%m-%d %H:%M')" "$1" "$2" >> "$S/red_ledger.tsv"
}
spec_member() { [ -s "$S/spec_stack.tsv" ] && cut -f3 "$S/spec_stack.tsv" | tr ' ,' '\n\n' | grep -qxF "$1"; }
# 21 Dec (coordinator, measured 06:43-09:43): database and quality runs start together, instead of database first, when
# every database member's READY named a green files=true db-preview (one line "name<TAB>sha<TAB>run" in dbpv_ok.tsv, written
# by the Lead from the READY note) whose migrations and pgTAP files are byte-identical to the READY sha. A database red still
# blocks the merge and cancels the quality run. PAR_DB=0 turns it off.
par_db_ok() { # $1 members (name=sha,...) → 0 when the parallel start is allowed
  [ "${PAR_DB:-1}" = 1 ] || return 1
  local p n s run rs own p1=${1%%,*}
  renumber_only "${p1%%=*}" "${p1#*=}" && return 1
  for p in ${1//,/ }; do mig_ahead "${p#*=}" && return 1; done
  # 21 Dec 22:0x (coordinator): the next number starts both runs without a named preview; quality's own database job repeats
  # the same checks, and database first cost the chain 10-16 min in 47 of 54 trains. PAR_NEEDS_PREVIEW=1 = the old check.
  [ "${PAR_NEEDS_PREVIEW:-0}" = 1 ] || return 0
  for p in ${1//,/ }; do n=${p%%=*}; s=${p#*=}
    # only the item's own database files count: a merge of int after the preview brings int's migrations, not the item's
    own=$(git diff --name-only "$(git merge-base "$s" "origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)")" "$s" -- supabase/migrations supabase/tests/database)
    [ -n "$own" ] || continue
    run=$(awk -F'\t' -v n="$n" -v s="$s" '$1==n && $2==s {print $3}' "$S/dbpv_ok.tsv" 2>/dev/null | tail -1); [ -n "$run" ] || return 1
    rs=$(gh run view "$run" --json conclusion,headSha --jq '"\(.conclusion) \(.headSha)"' 2>/dev/null)
    [ "${rs%% *}" = success ] || return 1
    git fetch -q origin "${rs#* }" 2>/dev/null; same_or_renumbered "${rs#* }" "$s" "$own" || return 1
  done; return 0
}
# 21 Dec 09:43 (coordinator): the preview's own files may differ from the READY only by the migration renumber, the
# same proof renumber_only uses (every own file equals the preview's file with OLD→NEW applied)
same_or_renumbered() { # $1 preview sha, $2 READY sha, $3 the READY's own database files → 0 when identical or renumbered
  local f of o n
  git diff --quiet "$1" "$2" -- $3 && return 0
  o=$(item_migs "$1" | awk '{print $1}'); n=$(item_migs "$2" | awk '{print $1}')
  [ -n "$o" ] && [ -n "$n" ] && [ "$o" != "$n" ] || return 1
  for f in $3; do of=${f//$n/$o}
    [ "$(git show "$1:$of" 2>/dev/null | sed "s/$o/$n/g" | git hash-object --stdin)" = "$(git show "$2:$f" 2>/dev/null | git hash-object --stdin)" ] || return 1
  done
}
# 21 Dec 15:0x (coordinator, red trigger #4357): a db-first train whose database job finished after int gained a migration
# (a lower number merged meanwhile) must not start its quality run on the old base: the tree lacks that migration and
# project_scale reports a gap. → 0 when int's newest tip holds a migration file the train branch does not.
stale_mig_base() { # $1 train branch
  local tb ib; tb=$(git ls-remote origin "refs/heads/$1" | cut -f1); [ -n "$tb" ] || return 1
  git fetch -q origin "$tb" 2>/dev/null
  ib="origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)"
  [ -n "$(comm -13 <(git ls-tree --name-only "$tb" supabase/migrations/ | sort) <(git ls-tree --name-only "$ib" supabase/migrations/ | sort))" ]
}
db_par_state() { awk -F'\t' -v b="$1" '$2==b && ($4=="dbpar"||$4=="dbok"||$4=="dbred"){print $4}' "$TRAINS" | tail -1; }
spec_branch() { [ -s "$S/spec_stack.tsv" ] && [ "$(cut -f2 "$S/spec_stack.tsv")" = "$1" ]; }
spec_ready() { [ "$(git ls-remote origin "refs/ready/$1" | cut -f1)" = "$2" ]; }
spec_stack_tick() { # 19 Dec (coordinator 12:4x, this cycle's one change): while the lowest missing number runs its own
  # quality run, its db-green successors sat idle (#5206 db-green 10:08, merged 11:49). ONE speculative stack (the running
  # item + its consecutive db-green or waiting-green successors, <= STACK_MAX) runs in parallel. The running item red or
  # gone -> the stack is cancelled at once (ledger line); a green stack merges them all. SPEC_STACK=0 off; SPEC_DRY=1 logs only.
  local f="$S/spec_stack.tsv" lo br mem lost brst bid want lowp p pl base rdy top pick k num q st
  if [ -s "$f" ]; then
    IFS=$'\t' read -r lo br mem < "$f"
    # 21 Dec (coordinator, fault fix): an older void row can carry the same run id (1259: green + void, a good stack was
    # cancelled); green wins over running, running over the rest
    lost=$(awk -F'\t' -v i="$lo" '$1==i{l=$4; if($4=="green")g=1; if($4=="running")r=1} END{print (g ? "green" : (r ? "running" : l))}' "$TRAINS")
    brst=$(awk -F'\t' -v b="$br" '$2==b{print $4}' "$TRAINS" | tail -1)
    bid=$(awk -F'\t' -v b="$br" '$2==b{print $1}' "$TRAINS" | tail -1)
    if [ "$brst" = running ] && [ "$lost" != running ] && [ "$lost" != green ]; then
      if [ "${SPEC_DRY:-0}" != 1 ]; then
        gh run cancel "$bid" >/dev/null 2>&1
        awk -F'\t' -v OFS='\t' -v b="$br" '$2==b && $4=="running"{$4="void"} 1' "$TRAINS" > "$TRAINS.sp" && mv "$TRAINS.sp" "$TRAINS"
        git push -q origin --delete "$br" 2>/dev/null
        printf '%s\t%s\t%s\tqueue\tspeculative stack cancelled: its lower item run %s is %s\tmachinery (spec stack)\t0\n' "$(date '+%m-%d %H:%M')" "$bid" "$br" "$lo" "${lost:-gone}" >> "$S/red_ledger.tsv"
      fi
      log "SPEC-STACK CANCELLED $br run $bid: the lower item's run $lo is ${lost:-gone}; members wait on their own rows"
      rm -f "$f"; return
    fi
    [ "$brst" = running ] && return
    log "SPEC-STACK DONE $br run $bid: ${brst:-gone}"; rm -f "$f"; return
  fi
  [ "${SPEC_STACK:-1}" = 1 ] || return
  want=$(int_next_mig)
  # 22 Dec (coordinator): the lower run may itself be a stack (its members stand in number order); before, everything behind
  # a stack waited until that stack had merged.
  lowp=$(awk -F'\t' '$4=="running" {print $1" "$3}' "$TRAINS" | while read -r id m; do
    f1=${m%%,*}; [ "$(item_migs "${f1#*=}" </dev/null | awk '{print $1}')" = "$want" ] && { echo "$id $m"; break; }; done)
  [ -n "$lowp" ] || return
  lo=${lowp%% *}; p=${lowp#* }; pl=${p##*,}
  top=$(item_migs "${pl#*=}" | awk '{print $NF}'); want=$(( $(num10 "$top" spec_top || echo -1) + 1 )); pick="${p//,/ }"; k=$(echo $pick | wc -w | tr -d ' '); base=$k
  # 22 Dec (coordinator, found by the Lead): one question for all ready refs. Asking for each of the 299 items that ever
  # passed, one by one, held the whole pass for three to four minutes while a number was in tests.
  rdy=$(git ls-remote origin 'refs/ready/*' 2>/dev/null | awk '{sub("^refs/ready/","",$2); print $2"="$1}')
  # 25 Dec (Lead, fault fix): a lower item that was handed in anew or set aside carries no stack; its run was cancelled, and
  # until GitHub said so every pass built the old commit again.
  for q in $pick; do echo "$rdy" | grep -qxF "$q" || return; done
  while read -r num q; do [ -z "$num" ] && continue
    w=$(fits_next "$want" $(item_migs "${q#*=}")) || break; held "${q%%=*}" && break; pick="$pick $q"
    want=$w; k=$((k+1)); [ $k -ge "${STACK_MAX:-3}" ] && break
  done < <(awk -F'\t' '$4=="dbgreen" || $4=="green" {print $3}' "$TRAINS" | tr ',' '\n' | sort -u | while read -r m; do
      echo ",$p," | grep -qF ",$m," && continue; echo "$rdy" | grep -qxF "$m" || continue
      # An item without a migration cannot extend a numbered stack; listed bare, its name would hit
      # the base-10 arithmetic above and kill the queue (06:45, a green non-migration train).
      mg=$(item_migs "${m#*=}" | awk '{print $NF}'); [ -n "$mg" ] || continue
      echo "$mg $m"; done | sort -n)
  [ $k -gt $base ] || return
  # 19 Dec 15:46: a set already tried (a member skipped for a conflict) is not built again until a sha changes
  grep -qxF "$pick" "$S/spec_tried.txt" 2>/dev/null && return
  if [ "${SPEC_DRY:-0}" = 1 ]; then log "SPEC-STACK DRY would build:$(printf ' %s' $pick | sed -E 's/=([0-9a-f]{10})[0-9a-f]*/=\1/g') (lower run $lo)"; return; fi
  local before; before=$(wc -l < "$TRAINS")
  SPEC_ALLOW_BUSY=1 SKIP_DB_FIRST=1 build_train $pick
  [ "$(wc -l < "$TRAINS")" -gt "$before" ] || return
  IFS=$'\t' read -r bid br mem st < <(tail -1 "$TRAINS")
  echo "$pick" >> "$S/spec_tried.txt"
  if [ "$(echo "$mem" | tr ',' '\n' | wc -l | tr -d ' ')" -le "$base" ]; then   # every successor was skipped (conflict): the lower items alone duplicate their run
    gh run cancel "$bid" >/dev/null 2>&1
    awk -F'\t' -v OFS='\t' -v b="$br" '$2==b && $4=="running"{$4="void"} 1' "$TRAINS" > "$TRAINS.sp" && mv "$TRAINS.sp" "$TRAINS"
    git push -q origin --delete "$br" 2>/dev/null
    log "SPEC-STACK DROPPED $br run $bid: only the lower item was left (its successors conflict); not retried for this set"; return
  fi
  printf '%s\t%s\t%s\n' "$lo" "$br" "$mem" > "$f"
  log "SPEC-STACKED $br run $bid while run $lo decides the lower item: $mem"
}
own_red_verdict() { # $1 sha, $2 its failed one-member run → covered | retrain | block
  local t; t=$(train_of "$1"); [ "${t##*$'\t'}" = green ] && { echo covered; return; }
  [ -f "$(int_redset)" ] && gap_retrain_ok "$1" "$2" && { echo retrain; return; }
  echo block
}
update_trains() {
  # 22 Dec (coordinator): reads a copy and carries over what a train built in the background appended meanwhile; with
  # passes that follow each other faster, such a row was more likely to be lost when the new table replaced the old one.
  local tmp seen; tmp=$(mktemp); cp "$TRAINS" "$tmp.in"; seen=$(wc -l < "$tmp.in" | tr -d ' ')
  while IFS=$'\t' read -r id br mem st; do
    if [ "$st" = dbgreen ]; then
      p1=${mem%%,*}; n1=${p1%%=*}; s1=${p1#*=}
      if spec_member "$p1"; then printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" "$st" >> "$tmp"; continue; fi   # 19 Dec: waits for the spec stack
      if grep -qxF "$p1" "$S/stacked.txt" 2>/dev/null; then st=void; log "DEFERRED $br joined a stacked train: $n1"
      elif [ "$(git ls-remote origin "refs/ready/$n1" | cut -f1)" != "$s1" ]; then st=void; log "DEFERRED $br dropped: $n1 replaced"
      # 22 Dec (Lead, fault fix): green in a stack, but the merge pass met it before its lower numbers (1271, 01:37): it is
      # merged in this tick's merge pass; it was built and tested a second time instead.
      elif [ "$(train_of "$s1" | awk -F'\t' '{print $4}')" = green ]; then st=void; log "DEFERRED $br dropped: $n1 is green already"
      # 25 Dec (Lead, fault fix): an item set aside keeps its green database row and waits. It was kept out of the stack
      # only, and its old train got a quality run of its own (5457, 04:53).
      elif held "$n1"; then :
      elif ! mig_ahead "$s1"; then
        # 13 Dec: consecutive deferred items with green database jobs go into ONE quality train (≤STACK_MAX, default 3;
        # 19 Dec coordinator: 6 for the bank chain; in
        # number order, stacked on int); a red train falls back to per-member runs as usual
        # A member whose migration already reached int has no number left; it cannot join a stack, so it is skipped
        # (an empty number left the item name in the number field and the 10# below killed the queue, 20 Dec 16:07).
        stack=$(awk -F'\t' '$4=="dbgreen"{print $3}' "$TRAINS" | while read -r m; do p=${m%%,*}; mg=$(item_migs "${p#*=}" | awk '{print $NF}'); [ -n "$mg" ] || continue
          # 22 Dec (Lead, fault fix): every row's sha is compared with its ready ref, not only the first one's: a replaced
          # sha joined the stack, and the run was cancelled as superseded (1291, 07:32).
          spec_ready "${p%%=*}" "${p#*=}" </dev/null || continue; echo "$mg $p"; done | sort -n)
        want=$(int_next_mig); pick=""; k=0
        while read -r num p; do [ -z "$num" ] && continue
          w=$(fits_next "$want" $(item_migs "${p#*=}")) || break; held "${p%%=*}" && break; pick="$pick $p";   # 19 Dec: a held item never joins a stack
          want=$w; k=$((k+1)); [ $k -ge "${STACK_MAX:-3}" ] && break
        done <<< "$stack"
        # 14 Dec: also a single item is rebuilt on the current int: its old train predates the lower numbers, and the
        # project_scale gap check failed on it twice (#3713 s3, #3637 s2), one full run lost each time
        # 19 Dec: every dbgreen row recomputes the same stack from int's next number; 4a got four identical trains at
        # 03:50 (three full runs lost). A stack with a member already in a stacked train is not built again.
        dup=0; for p in $pick; do grep -qxF "$p" "$S/stacked.txt" 2>/dev/null && { dup=1; break; }; done
        # 22 Dec (Lead, fault fix): only what is really in the built train counts as stacked. A member left out (conflict, a
        # hole, no free slot) keeps its green database row and waits; it was thrown away before (1274, 02:19).
        if [ $dup = 1 ]; then :
        elif [ $k -ge 1 ]; then
          rows=$(wc -l < "$tmp"); built=""
          TRAINS_OUT="$tmp" SKIP_DB_FIRST=1 build_train $pick
          [ "$(wc -l < "$tmp")" -gt "$rows" ] && built=$(tail -1 "$tmp" | cut -f3 | tr ',' '
')
          if [ -n "$built" ]; then echo "$built" >> "$S/stacked.txt"; log "STACKED quality train for consecutive deferred items: $(echo "$built" | tr '
' ' ')"; fi
          echo "$built" | grep -qxF "$p1" && st=void
        else
          gh workflow run quality.yml --ref "$br" >/dev/null 2>&1
          nid=$(new_run quality.yml "$br")
          [ -n "$nid" ] && { log "TRAIN $br gap closed; quality run $nid: $mem"; id=$nid; st=running; }
        fi
      else
        age=$(( $(date +%s) - $(stat -f %m "$TRAINS") )); m=$(int_next_mig)
        holder=$(git ls-remote origin "refs/migby/$m/*" | sed 's#.*refs/migby/[0-9]*/##' | head -1)
        grep -q "PARKED-HOLDER $m" "$LOG" || { [ -n "$(grep "DEFERRED $br" "$LOG" | head -1)" ] && \
          [ $(( $(date +%s) - $(date -j -f '%m-%d %H:%M' "$(grep "DEFERRED $br" "$LOG" | head -1 | cut -c1-11)" +%s 2>/dev/null || date +%s) )) -gt 1200 ] && \
          log "PARKED-HOLDER $m held by ${holder:-nobody} while $n1 waits >20 min: release it and renumber"; }
      fi
      printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" "$st" >> "$tmp"
      # 21 Dec (coordinator): a waiting row that ends void (joined a stack, replaced, duplicate stack) leaves no branch behind
      [ "$st" = void ] && git push -q origin --delete "$br" 2>/dev/null; continue
    fi
    if [ "$st" = dbpar ]; then
      r=$(gh run view "$id" --json status,conclusion --jq '"\(.status) \(.conclusion)"' 2>/dev/null)
      case "$r" in
        "completed success") st=dbok; log "TRAIN $br database green ($id), parallel quality decides: $mem" ;;
        "completed cancelled") st=dbred; log "TRAIN VOID $br parallel db-preview $id (cancelled): quality run cancelled, members return to the next train"
          qid=$(awk -F'\t' -v b="$br" '$2==b && $4=="running"{print $1}' "$TRAINS" | tail -1); [ -n "$qid" ] && gh run cancel "$qid" >/dev/null 2>&1 ;;
        completed*) if infra_retry "$id" "$br"; then printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" dbpar >> "$tmp"; continue; fi
          st=dbred; log "TRAIN RED $br parallel db-preview $id: database job failed"
          qid=$(awk -F'\t' -v b="$br" '$2==b && $4=="running"{print $1}' "$TRAINS" | tail -1); [ -n "$qid" ] && gh run cancel "$qid" >/dev/null 2>&1 && log "TRAIN $br quality run $qid cancelled (database red)"
          for p in ${mem//,/ }; do n=${p%%=*}; s=${p#*=}
            [ "$(git ls-remote origin "refs/ready/$n" | cut -f1)" = "$s" ] && move "refs/ready/$n" "refs/blocked/$n" "$s" && log "BLOCKED $n ${s:0:10}: database job $id failed (parallel run)"
          done ;;
      esac
      printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" "$st" >> "$tmp"; continue
    fi
    if [ "$st" = dbcheck ]; then
      r=$(gh run view "$id" --json status,conclusion --jq '"\(.status) \(.conclusion)"' 2>/dev/null)
      case "$r" in
        "completed success")
          p1=${mem%%,*}; n1=${p1%%=*}; s1=${p1#*=}
          if renumber_only "$n1" "$s1"; then st=green; log "TRAIN GREEN $br database green ($id) on a renumber-only item: $mem"
          elif mig_ahead "$s1"; then st=dbgreen; log "DEFERRED $br database green ($id); quality waits until int reaches $(item_migs "$s1" | awk '{print $1}'): $mem"
          elif stale_mig_base "$br"; then
            # rebuild on int's tip; a fresh database job runs beside the quality run (the item's migration never met the one
            # that landed), and its red blocks the merge as on the parallel path
            log "TRAIN $br database green ($id) but int gained a migration since its build: REBUILD on int before quality: $mem"
            st=void; git push -q origin --delete "$br" 2>/dev/null
            TRAINS_OUT="$tmp" PAR_FORCE=1 build_train ${mem//,/ }
          else
            gh workflow run quality.yml --ref "$br" >/dev/null 2>&1
            nid=$(new_run quality.yml "$br")
            if [ -n "$nid" ]; then log "TRAIN $br database green ($id); quality run $nid: $mem"; id=$nid; st=running; fi
          fi ;;
        "completed cancelled") st=void; log "TRAIN VOID $br db-preview $id (cancelled)"; git push -q origin --delete "$br" 2>/dev/null ;;
        completed*) if infra_retry "$id" "$br"; then printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" dbcheck >> "$tmp"; continue; fi
          st=red; log "TRAIN RED $br db-preview $id: database job failed"
          for p in ${mem//,/ }; do n=${p%%=*}; s=${p#*=}
            [ "$(git ls-remote origin "refs/ready/$n" | cut -f1)" = "$s" ] && move "refs/ready/$n" "refs/blocked/$n" "$s" && log "BLOCKED $n ${s:0:10}: database job $id failed (fail-fast, no quality run)"
          done; git push -q origin --delete "$br" 2>/dev/null ;;
      esac
      printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" "$st" >> "$tmp"; continue
    fi
    if [ "$st" = running ]; then
      r=$(gh run view "$id" --json status,conclusion --jq '"\(.status) \(.conclusion)"' 2>/dev/null)
      # 21 Dec: a parallel database run still in flight holds the verdict of a train; a database red voids this quality run.
      # An item that stands on the tip of int merges on its own full run alone, which holds the same database tests.
      case "$(db_par_state "$br")" in
        dbpar) case "$r" in completed*) printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" running >> "$tmp"; continue ;; esac ;;
        dbred) gh run cancel "$id" >/dev/null 2>&1; printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" void >> "$tmp"; git push -q origin --delete "$br" 2>/dev/null; continue ;;
      esac
      if [ "$r" = "completed failure" ] && infra_retry "$id" "$br"; then printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" running >> "$tmp"; continue; fi
      # One-member train red: green-on-debt when every failure is already int's own.
      if [ "$r" = "completed failure" ] && [ "${mem//[^,]/}" = "" ]; then
        rs=$(int_redset)
        if [ ! -f "$rs" ]; then   # int's red set still being measured: look again next loop, block nothing yet
          printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" running >> "$tmp"; continue
        fi
        if [ -z "$(comm -23 <(red_ids "$id") "$(base_redset "${mem#*=}")")" ]; then
          log "GREEN-ON-DEBT $br run $id: every failure is already int's own ($mem)"
          git push -q origin --delete "$br" 2>/dev/null
          printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" green >> "$tmp"; continue
        fi
      fi
      case "$r" in
        "completed success") st=green; log "TRAIN GREEN $br run $id: $mem" ;;
        "completed cancelled") st=void; log "TRAIN VOID $br run $id (cancelled): members return to the next train"
          # 19 Dec: a cancelled stacked train releases its members, or their dbgreen rows are voided as "joined" forever
          for p in ${mem//,/ }; do grep -vxF "$p" "$S/stacked.txt" > "$S/stacked.tmp" 2>/dev/null; mv "$S/stacked.tmp" "$S/stacked.txt"; done ;;
        completed*) st=red
           if spec_branch "$br"; then st=void; mem_loop=""; log "SPEC-STACK RED $br run $id: row voided, so every member falls back to its own row and the normal per-member path (judged as usual, never blocked by the stack)"
             printf '%s\t%s\t%s\tqueue\tspeculative stack red: members fall back to their own path\tmachinery (spec stack)\t0\n' "$(date '+%m-%d %H:%M')" "$id" "$br" >> "$S/red_ledger.tsv"; else log "TRAIN RED $br run $id ($r): each member gets its own run"; mem_loop=${mem//,/ }; fi
           for p in $mem_loop; do n=${p%%=*}; s=${p#*=}
             # only members still READY at this exact sha (a lane may have withdrawn or replaced it)
             [ "$(git ls-remote origin "refs/ready/$n" | cut -f1)" = "$s" ] || { log "TRAIN RED: $n ${s:0:10} withdrawn or replaced, no own run"; continue; }
             # a one-member train WAS the item's own run: block it, never run it a second time
             if [ "${mem//[^,]/}" = "" ]; then
               # 19 Dec (coordinator, fault fix): the third block path behaves like the other two (5248 at 13:12)
               case "$(own_red_verdict "$s" "$id")" in
                 covered) log "NOT BLOCKED $n ${s:0:10}: own run $id red, but a green train covers this sha (that verdict merges it)"; continue ;;
                 retrain) gap_retrain_do "$n" "$s" "$id"; st=void; continue ;;
               esac
               move "refs/ready/$n" "refs/blocked/$n" "$s" && log "BLOCKED $n ${s:0:10}: quality run $id failure (own run)"; continue; fi
             git push -q -f origin "$s:refs/heads/check/$n" 2>/dev/null && gh workflow run quality.yml --ref "check/$n" >/dev/null 2>&1
           done ;;
      esac
      [ "$st" != running ] && git push -q origin --delete "$br" 2>/dev/null
    fi
    printf '%s\t%s\t%s\t%s\n' "$id" "$br" "$mem" "$st" >> "$tmp"
  done < "$tmp.in"
  tail -n +$((seen + 1)) "$TRAINS" >> "$tmp"; rm -f "$tmp.in"
  mv "$tmp" "$TRAINS"
}
pregate() { # $1 worktree, $2 base sha → prints the failing lint files (empty = pass)
  local w=$1 base=$2 ch t=()
  ch=$(git -C "$w" diff --name-only "$base" HEAD)
  echo "$ch" | grep -q '^lib/.*\.dart$' && t+=(test/lint/code_health_test.dart test/lint/layering_test.dart \
    test/lint/file_length_test.dart test/lint/data_names_test.dart test/lint/json_decoding_test.dart)
  echo "$ch" | grep -qE '^lib/.*/(presentation|ui)/' && t+=($(cd "$w" && ls test/lint/setstate_budget*_test.dart test/lint/page_language*_test.dart 2>/dev/null))
  echo "$ch" | grep -qE '^lib/l10n/' && t+=(test/i18n/arb_identical_test.dart test/lint/arb_plural_test.dart)
  echo "$ch" | grep -qE '^lib/features/me/' && t+=(test/ux/me_experience_test.dart)   # 48dp chips etc. (S2b)
  # New lib/ files trip whole-tree lints (S1: visual_tokens, one_kit, register, sentence joins). Add those
  # named lints, NOT the whole test/lint: a whole-folder run takes the long lock and waited 17+ min behind lanes.
  git -C "$w" diff --name-only --diff-filter=A "$base" HEAD | grep -q '^lib/.*\.dart$' && \
    t+=(test/lint/visual_tokens_test.dart test/lint/one_kit_test.dart test/lint/arb_register_test.dart \
        test/lint/sentence_joins_test.dart test/lint/label_value_joins_test.dart test/lint/file_length_test.dart)
  [ ${#t[@]} -eq 0 ] && return
  # The shared long lock is busy (a lane's whole-folder run): do not queue behind it; CI checks this train instead.
  if [ -d /tmp/deskilo-guarded-test.lock ]; then
    echo "$(date '+%m-%d %H:%M') PREGATE skipped: test lock held by $(cut -c1-60 /tmp/deskilo-guarded-test.lock/what 2>/dev/null)" >> "$LOG"; return
  fi
  local u=($(printf '%s\n' "${t[@]}" | sort -u)) i
  # Through the memory guard (owner rule: bare flutter test once kernel-panicked this Mac). Chunks of <=5 files take
  # the guard's SMALL lock, which does not wait for the long whole-folder runs of the lanes.
  # If the lock keeps us waiting more than PREGATE_WAIT (480 s) before a chunk starts, give up the pre-gate (never run
  # unlocked): CI capacity sitting idle costs more than an unchecked train. The perl alarm kills the waiting guard.
  for ((i=0; i<${#u[@]}; i+=5)); do
    (cd "$w" && perl -e 'alarm shift; exec @ARGV' $(( ${PREGATE_WAIT:-480} + 900 )) \
       env GUARD_MAX_SECONDS=900 ~/.claude/hooks/guarded-flutter-test.sh --reporter=expanded "${u[@]:i:5}" 2>&1)
  done | grep -E '\[E\]|Some tests failed|Error: ' | grep -oE 'test/[a-z0-9_/]+_test\.dart[^[]{0,100}' | sort -u | head -4 | tr '\n' ';'
}
renumber_pass() { # 14 Dec: the queue assigns migration numbers, not the lane. Every ready database item is
  # renumbered mechanically (renumber_item.sh) so the ready items continue int without a gap, in their current number
  # order; the ready ref moves to the renumbered commit, which is what the db job, CI and the merge then see.
  # QUEUE_RENUMBER=0 turns it off. An UNEXPECTED place (a literal in lib code) keeps the old path and is logged.
  [ "${QUEUE_RENUMBER:-1}" = 1 ] || return
  local nx m n s k out rc r
  nx=$(int_next_mig)
  git ls-remote origin 'refs/ready/*' | while read -r s r; do n=${r#refs/ready/}; case "$n" in fix/int-*) continue ;; esac
      git fetch -q origin "$r" 2>/dev/null; m=$(item_migs "$s" | awk '{print $1}')
      # 14 Dec: an item already in a live train sorts first and keeps its number (renumbering it would discard its run)
      case "$(train_of "$s" | awk -F'\t' '{print $4}')" in running|dbcheck|dbgreen) live=0 ;; *) live=1 ;; esac
      [ -n "$m" ] && echo "$live $(num10 "$m" hol_list || echo -1) $n $s"; done \
    | sort -k1,1n -k2,2n | while read -r live m n s; do
      k=$(item_migs "$s" | wc -w | tr -d ' ')
      if [ "$m" != "$nx" ] && ! grep -qF "RENUMBER-UNEXPECTED $n ${s:0:10}" "$LOG"; then
        out=$(bash "$S/renumber_item.sh" "$s" "$nx" 2>&1); rc=$?; r=$(echo "$out" | tail -1)
        if [ $rc = 0 ] && [ ${#r} = 40 ] && [ "$r" != "$s" ] && git push -q origin "+$r:refs/ready/$n" 2>/dev/null; then
          log "RENUMBERED $n ${s:0:10} → ${r:0:10}: migration $m → $nx (the queue assigns numbers)"; cp "$S/renum_last.txt" "$S/renum_${n//\//_}_${r:0:10}.txt"
        else log "RENUMBER-UNEXPECTED $n ${s:0:10}: rc=$rc $(echo "$out" | tail -1 | cut -c1-120); old path"; fi
      fi
      nx=$((nx + k))
    done
}
behind_only() { # $1 members → 0 for one item whose numbers do not follow int yet (a renumbered green item keeps its own path)
  case "$1" in *,*) return 1 ;; esac
  renumber_only "${1%%=*}" "${1#*=}" && return 1
  mig_ahead "${1#*=}"
}
# 22 Dec (coordinator): a pass used to start every four minutes whatever happened, and an item needs about five passes. Now the
# next pass starts as soon as something changed: a ready, blocked or int ref, a new train row, or a finished run. One git
# read and one GitHub read per NAP_STEP; at least one step lies between two passes, POLL is the longest wait.
marks() { git ls-remote origin 'refs/ready/*' 'refs/blocked/*' 'refs/heads/int/v3-r*' 2>/dev/null; cat "$TRAINS"; }
WOKEN=" "
nap() { # $1 the marks at the start of this pass
  local t=0 now id
  while [ "$t" -lt "$POLL" ]; do
    sleep "${NAP_STEP:-30}"; t=$((t + ${NAP_STEP:-30}))
    now=$(marks); case "$now" in *refs/heads/int/*) [ "$now" = "$1" ] || return 0 ;; esac   # no answer from git: keep waiting
    for id in $(comm -12 <(awk -F'\t' '$4=="running"||$4=="dbcheck"||$4=="dbpar"{print $1}' "$TRAINS" | sort -u) \
        <(gh run list --limit 60 --json databaseId,status --jq '.[]|select(.status=="completed")|.databaseId' 2>/dev/null | sort -u)); do
      case "$WOKEN" in *" $id "*) ;; *) WOKEN="$WOKEN$id "; return 0 ;; esac   # each finished run wakes the queue once
    done
  done
}
build_train() { # args: name=sha ...
  # HOLD (12 Dec): while int itself is red, every run would fail for int's reasons. With $S/HOLD present, only the
  # repair item named in it gets a run; everything else waits, unblocked. Remove the file when the repair has merged.
  if [ -f "$S/HOLD" ]; then set -- $(for p in "$@"; do [ "${p%%=*}" = "$(cat "$S/HOLD")" ] && echo "$p"; done); [ $# -eq 0 ] && return; fi
  [ "$(grep -c $'\trunning$' "$TRAINS")" -ge "${TRAIN_PAR:-3}" ] && return   # ~20 job slots = 2 runs at once
  local busy; busy=$(grep $'\trunning$' "$TRAINS" | cut -f3 | tr ',' '\n' | cut -d= -f2)
  # 18 Dec: say what is being built before the local merge+regen, which can take minutes ("looks stuck" cost two nudges)
  log "BUILDING train for: $(printf '%s ' "$@" | sed -E 's/=([0-9a-f]{10})[0-9a-f]*/=\1/g')"
  set -- $(for p in "$@"; do { [ "${SPEC_ALLOW_BUSY:-0}" != 1 ] && echo "$busy" | grep -qx "${p#*=}"; } || echo "$p"; done)   # not already on a train (19 Dec: the spec stack's lower item is)
  [ $# -eq 0 ] && return
  local N I br members="" p n s
  N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1); I=origin/int/v3-r$N
  [ -d "$TW" ] || git worktree add -q --detach "$TW" "$I" 2>/dev/null
  git -C "$TW" merge --abort 2>/dev/null; git -C "$TW" reset -q --hard 2>/dev/null; git -C "$TW" clean -fdq 2>/dev/null
  git -C "$TW" checkout -q --detach "$I" && git -C "$TW" reset -q --hard "$I" || { log "TRAIN build failed: cannot check out $I in $TW"; return; }
  (cd "$TW" && flutter pub get --offline >/dev/null 2>&1 || flutter pub get >/dev/null 2>&1)
  # Pre-gate (11 Dec): ratchet lints on the train before CI. A red train costs every member a full run (~200 job-min
  # each). ONE lint run on the combined train (one wait for the test lock); only if it is red, each member is
  # re-checked alone to find and block the culprit(s).
  local start; start=$(git -C "$TW" rev-parse HEAD)
  for p in "$@"; do n=${p%%=*}; s=${p#*=}
    if git -C "$TW" merge -q --no-edit -m "train: $n" "$s" >/dev/null 2>&1 && ! edge_lint_fails "$TW" "$n" "$s" && ! pre_lint_fails "$TW" "$n" "$s"; then members="$members,$p"
      # 25 Dec: a merge without a conflict can still leave the audit stale; a generator that fails leaves it to the run
      if audit_needs "$TW" HEAD^1 "$s"; then : > "$GEN_WHY"
        if audit_build "$TW" && git -C "$TW" commit -q --amend --no-edit; then log "TRAIN $n ${s:0:10}: $AUDIT rebuilt in the train"
        else git -C "$TW" reset -q --hard; log "TRAIN $n ${s:0:10}: $AUDIT not rebuilt ($(cat "$GEN_WHY"))"; fi
      fi
    elif [ -n "$(git -C "$TW" log -1 --format=%s 2>/dev/null | grep -F "train: $n")" ]; then   # merged, but deno lint or the pre-lint failed
      git -C "$TW" reset -q --hard HEAD~1; if ! move "refs/ready/$n" "refs/blocked/$n" "$s"; then : > "$S/prelint_red.txt"
      elif [ -s "$S/prelint_red.txt" ]; then log "BLOCKED $n ${s:0:10}: PRE-LINT RED $(tr '\n' ' ' < "$S/prelint_red.txt")"; : > "$S/prelint_red.txt"
      else log "BLOCKED $n ${s:0:10}: deno lint on supabase/functions fails (the batch PR's typecheck · deploy job)"; fi
    elif regen_train_conflicts "$TW"; then members="$members,$p"; log "TRAIN $n ${s:0:10}: generated-file conflicts regenerated in the train"
    else git -C "$TW" merge --abort 2>/dev/null; git -C "$TW" reset -q --hard 2>/dev/null   # a half-written generated file stops the abort
      if grep -q '^no room' "$GEN_WHY"; then no_room "$n" "$s"
      elif [ -z "$members" ]; then   # conflicts with int itself, not with a co-member: block it, or it heads the line forever
        if ! move "refs/ready/$n" "refs/blocked/$n" "$s"; then :
        elif [ -s "$GEN_WHY" ]; then log "BLOCKED $n ${s:0:10}: a generator of the merged tree $(cat "$GEN_WHY")"
        else log "BLOCKED $n ${s:0:10}: conflicts with int (merge int via merge_int.sh and re-ready)"; fi
      elif [ -s "$GEN_WHY" ]; then log "TRAIN skips $n ${s:0:10}: a generator of the merged tree $(cat "$GEN_WHY") (next train)"
      else log "TRAIN skips $n ${s:0:10}: conflicts with the other members (next train)"; fi
      # 22 Dec (Lead, fault fix): a stack for a full run ends at a migration that does not fit. 1272 + 1274 without 1273 got
      # a quality run that could only end red (project_scale_test: a number is missing).
      if [ "${SKIP_DB_FIRST:-0}" = 1 ] && [ -n "$(item_migs "$s" | tr -d ' ')" ]; then log "TRAIN stack ends before $n: later numbers wait for it"; break; fi
    fi
  done
  # Lints now run per item in pregate_worker.sh (decoupled from trains; verdicts in checked.tsv). The candidate list
  # arrives ordered checked-pass first; unchecked items are only admitted when CI has spare room (see main loop).
  members=${members#,}; [ -z "$members" ] && return
  br="train/$(date +%H%M%S)"
  git -C "$TW" push -q origin "HEAD:refs/heads/$br" || return
  if [ "${SKIP_DB_FIRST:-0}" != 1 ] && [ -n "$(git -C "$TW" diff --name-only "$start" HEAD -- supabase/migrations supabase/tests | head -1)" ]; then
    # 13 Dec: a database item runs the database job first; the full quality run only once that is green
    # 21 Dec (coordinator): a stale-base rebuild (PAR_FORCE=1) always runs a fresh database job beside its quality run
    if [ "${PAR_FORCE:-0}" = 1 ] || par_db_ok "$members"; then
      gh workflow run db-preview.yml --ref "$br" >/dev/null 2>&1 || return
      id=$(new_run db-preview.yml "$br")
      [ -n "$id" ] || return
      gh workflow run quality.yml --ref "$br" >/dev/null 2>&1
      qid=$(new_run quality.yml "$br")
      if [ -n "$qid" ]; then
        printf '%s\t%s\t%s\tdbpar\n' "$id" "$br" "$members" >> "${TRAINS_OUT:-$TRAINS}"
        printf '%s\t%s\t%s\trunning\n' "$qid" "$br" "$members" >> "${TRAINS_OUT:-$TRAINS}"
        log "TRAIN $br PARALLEL db-preview $id + quality run $qid ($([ "${PAR_FORCE:-0}" = 1 ] && echo 'stale-base rebuild' || echo 'next number')): $members"
      else printf '%s\t%s\t%s\tdbcheck\n' "$id" "$br" "$members" >> "${TRAINS_OUT:-$TRAINS}" && log "TRAIN $br db-preview $id first: $members"; fi
      return
    fi
    # 22 Dec (coordinator, measured: 16 database-first runs, none red, each 10 to 20 minutes of waiting): an item behind other
    # numbers waits for them without a database run of its own. check.sh ran the whole suite before READY, and the merge
    # run it joins has a database job. DB_FIRST=1 = as before.
    if [ "${DB_FIRST:-0}" != 1 ] && behind_only "$members"; then
      printf 'nodb-%s\t%s\t%s\tdbgreen\n' "${br#train/}" "$br" "$members" >> "${TRAINS_OUT:-$TRAINS}"
      log "DEFERRED $br no database run of its own; quality starts with the numbers below it: $members"; return
    fi
    gh workflow run db-preview.yml --ref "$br" >/dev/null 2>&1 || return
    id=$(new_run db-preview.yml "$br")
    [ -n "$id" ] && printf '%s\t%s\t%s\tdbcheck\n' "$id" "$br" "$members" >> "${TRAINS_OUT:-$TRAINS}" && log "TRAIN $br db-preview $id first: $members"
    return
  fi
  gh workflow run quality.yml --ref "$br" >/dev/null 2>&1 || return
  id=$(new_run quality.yml "$br")
  [ -n "$id" ] && printf '%s\t%s\t%s\trunning\n' "$id" "$br" "$members" >> "${TRAINS_OUT:-$TRAINS}" && log "TRAIN $br run $id: $members"
}
# 22 Dec (coordinator, fault fix): a green item is not blocked because int moved during its merge push (the batch bridge
# and a merge in the same minute, #5459). It stays READY with its numbers, and the next pass merges it onto the new int.
# Only a refused push to int counts; the third refusal in a row of one sha blocks as before. A block starts the count again.
merge_retry() { # $1 item name, $2 sha, $3 the merge's output -> 0 when the item stays READY
  local k
  echo "$3" | grep -qE '! \[(remote )?rejected\] +[^ ]+ -> (refs/heads/)?int/v3-r[0-9]+ \((cannot lock ref|fetch first|non-fast-forward)' || return 1
  k=$(awk -v i=" $1 ${2:0:10}:" 'index($0," BLOCKED" i){n=0} index($0," MERGE-RETRY" i){n++} END{print n+0}' "$LOG")
  [ "$k" -lt 2 ] || return 1
  log "MERGE-RETRY $1 ${2:0:10}: int moved during the merge push (refusal $((k + 1)) of 3); stays READY, the next pass merges it onto the new int"
}
# 27 Dec (Lead, decided by the coordinator): tree_check.sh gave no verdict on the merged commit. The item stays READY and the next
# pass asks again; after the third time its green row goes, and a new train on the new int decides. Never a merge without an answer.
tree_unsure() { # $1 item name, $2 sha
  local k
  k=$(awk -v i=" $1 ${2:0:10}" 'index($0," TREE-CHECK GAVE UP" i){n=0} index($0," TREE-CHECK NO VERDICT" i){n++} END{print n+0}' "$LOG")
  [ "$k" -ge 3 ] || return 0
  awk -F'\t' -v OFS='\t' -v s="=$2" 'index($3,s) && ($4=="green"||$4=="red") {$4="void"} 1' "$TRAINS" > "$TRAINS.tc" && mv "$TRAINS.tc" "$TRAINS"
  log "TREE-CHECK GAVE UP $1 ${2:0:10}: three times without a verdict; a new train on the new int decides"
}
move() { # $1 from-ref $2 to-ref $3 sha
  # 25 Dec (Lead, fault fix): only the commit that was judged is moved. #5468 was handed in anew while its old commit was
  # being set aside, and the new hand-in was deleted with the old one.
  local now; now=$(git ls-remote origin "$1" 2>/dev/null | cut -f1)
  [ "$now" = "$3" ] || { log "NOT MOVED ${1#refs/ready/} ${3:0:10}: the ref holds ${now:-nothing}${now:+ (a newer hand-in)}, which stays"; return 1; }
  git push -q origin "$3:$2" 2>/dev/null; git push -q origin "--force-with-lease=$1:$3" ":$1" 2>/dev/null
  case "$2" in refs/blocked/*) hold_claim "${2#refs/blocked/}" "$3" ;; esac; }
# 21 Dec 15:4x (coordinator, future blocks only): a blocked migration item's number claim moves from refs/mig/N +
# refs/migby/N/<name> to refs/mighold/N/<name>. The number stays reserved (lowest-free skips held numbers), and the
# lane's re-READY recreates mig/N + migby with a plain create: no lane ever needs a forced push for its number.
hold_claim() { # $1 item name, $2 blocked sha
  local o n nm; nm=$(echo "$1" | tr '/' '_')
  git ls-remote origin "refs/migby/*/$nm" | while read -r _ o; do
    n=${o#refs/migby/}; n=${n%%/*}
    [ "$(git ls-remote origin "refs/mig/$n" | cut -f1)" = "$2" ] || continue   # only the blocked sha's own claim
    git push -q --atomic origin "$2:refs/mighold/$n/$nm" "--force-with-lease=refs/mig/$n:$2" ":refs/mig/$n" \
      "--force-with-lease=$o:$2" ":$o" 2>/dev/null && log "HOLD $n for $1 ${2:0:10}: claim moved to refs/mighold/$n/$nm (re-READY creates mig/$n + migby again, no force)"
  done
}
# a re-READY recreated its claim → the hold goes; another item claiming a held number → alert (collision)
hold_pass() {
  local h n nm who
  git ls-remote origin 'refs/mighold/*' | while read -r _ h; do
    n=${h#refs/mighold/}; nm=${n#*/}; n=${n%%/*}
    who=$(git ls-remote origin "refs/migby/$n/*" | sed 's#.*refs/migby/[0-9]*/##' | head -1)
    if [ "$who" = "$nm" ]; then git push -q origin ":$h" 2>/dev/null && log "HOLD $n released: ${nm} re-READY recreated its claim"
    elif [ -n "$who" ]; then grep -q "HOLD-COLLISION $n $who" "$LOG" || log "!! HOLD-COLLISION $n $who claimed a number held for $nm"
    elif git ls-tree --name-only "origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)" supabase/migrations/ | grep -q "/${n}_"; then
      git push -q origin ":$h" 2>/dev/null && log "HOLD $n released: the number is on int"; fi
  done
}
while :; do
  git fetch -q origin 'refs/heads/int/v3-r*:refs/remotes/origin/int/v3-r*' 2>/dev/null
  update_trains; seenmarks=$(marks); spec_stack_tick; : > "$S/train_candidates"; renumber_pass
  git ls-remote origin 'refs/ready/*' | while read -r sha ref; do
    name=${ref#refs/ready/}
    git fetch -q origin "$ref" 2>/dev/null || continue
    # 13 Dec: an item held by the coordinator (one name prefix per line in HOLD_ITEMS, e.g. feat/3636) is never taken
    held "$name" && continue
    # 13 Dec (bench: duplicate runs doubled job-min/item): a re-ready at a NEW sha cancels the old sha's run in flight
    awk -F'\t' -v n="$name=" -v s="$sha" '($4=="running"||$4=="dbcheck"||$4=="dbpar") && index($3,n) && !index($3,n s) {print $1"\t"$2}' "$TRAINS" | \
    while IFS=$'\t' read -r oid obr; do
      gh run cancel "$oid" >/dev/null 2>&1 && log "SUPERSEDED $name: run $oid ($obr) cancelled, the item was re-readied at ${sha:0:10}"
    done
    # 18 Dec: no tool line (attribution trailer) in the item's own commits; the same script the batch gate runs
    # (scripts/tool_lines_check.sh) over merge-base(newest int, item)..item. Checked once per sha (tool_checked.tsv).
    if ! grep -q "^$sha	pass$" "$S/tool_checked.tsv" 2>/dev/null; then
      tI=$(git rev-parse "origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)")
      tout=$(BASE=$(git merge-base "$tI" "$sha") HEAD=$sha bash scripts/tool_lines_check.sh 2>&1); trc=$?
      if [ $trc = 0 ]; then printf '%s\tpass\n' "$sha" >> "$S/tool_checked.tsv"
      else move "$ref" "refs/blocked/$name" "$sha"
        log "BLOCKED $name ${sha:0:10}: tool line in its commit messages (rule: no attribution trailer): $(echo "$tout" | grep -oE 'commit [0-9a-f]{9}' | sort -u | tr '\n' ' ')"; continue
      fi
    fi
    # 13 Dec: a run executes the workflow file of the commit under test, so an item that edits .github could weaken its
    # own checks: it waits for the Lead's review (its sha listed in GITHUB_REVIEWED) before any train takes it
    if [ -n "$(github_unreviewed "$sha" "$(git rev-parse "origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)")")" ] \
       && ! grep -qx "$sha" "$S/GITHUB_REVIEWED" 2>/dev/null; then
      move "$ref" "refs/blocked/$name" "$sha"; log "BLOCKED $name ${sha:0:10}: touches .github; needs the Lead's review (add the sha to GITHUB_REVIEWED, then re-ready)"; continue
    fi
    # 14 Dec: a real bank file must never reach the repo or CI. An item adding a bank-statement
    # file (OFX, QIF, CFONB, camt, MT940) waits until the Lead has checked it is synthetic (sha into BANKFILE_REVIEWED).
    bankf=$(git -c core.quotePath=false diff --no-renames --name-only --diff-filter=AM "$(git merge-base "$sha" "$(git rev-parse "origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)")")" "$sha" 2>/dev/null || echo "unreadable.ofx" )
    bankf=$(echo "$bankf" \
      | grep -iE '\.(ofx|qfx|qif|cfonb|cfo|sta|mt940|940|camt|052|053|054)$|camt[._-]?05[234].*\.xml$|cfonb[^/]*\.txt$' | head -3 | tr '\n' ' ')
    if [ -n "$bankf" ] && ! grep -qx "$sha" "$S/BANKFILE_REVIEWED" 2>/dev/null; then
      move "$ref" "refs/blocked/$name" "$sha"; log "BLOCKED $name ${sha:0:10}: adds bank-statement file(s) $bankf; held until the Lead checks they are synthetic (BANKFILE_REVIEWED)"; continue
    fi
    # 12 Dec: a block of an OLDER sha is moot once the item is re-readied at a new one
    bsha=$(git ls-remote origin "refs/blocked/$name" | cut -f1)
    [ -n "$bsha" ] && [ "$bsha" != "$sha" ] && git push -q origin --delete "refs/blocked/$name" 2>/dev/null && log "UNBLOCKED $name: re-readied at ${sha:0:10} (old block ${bsha:0:10} dropped)"
    # 12 Dec: int repairs (fix/int-*) are merged by the Lead directly; an item already inside int needs no run
    case "$name" in fix/int-*) grep -q "WAITS-FOR-LEAD $name ${sha:0:10}" "$LOG" || log "WAITS-FOR-LEAD $name ${sha:0:10}: fix/int-* is merged by the Lead directly (direct_merge.sh), not by a queue run"; continue ;; esac
    if git merge-base --is-ancestor "$sha" "$(git rev-parse "origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)")" 2>/dev/null; then
      git push -q origin --delete "$ref" 2>/dev/null; log "ALREADY IN INT $name ${sha:0:10}: ready ref dropped"; continue
    fi
    runs=$(gh run list --workflow quality.yml --commit "$sha" --limit 5 --json status,conclusion,createdAt,databaseId 2>/dev/null)
    newest=$(echo "$runs" | jq -r '.[0] // empty | "\(.status) \(.conclusion) \(.databaseId)"')
    green=$(echo "$runs" | jq -r '[.[]|select(.conclusion=="success")][0].databaseId // empty')
    case "$newest" in completed\ cancelled*) newest="" ;; esac   # a cancelled own run = no own run (trains take it)
    # 19 Dec (coordinator 02:55): re-queue switch. refs/requeue/<name> = this sha (set by requeue.sh only when every
    # failing id of the run is a base red) → the newest failed own run is ignored ONCE: its red train rows are voided and
    # the next train decides. requeue_ignored.txt keeps "sha run" so the same run is not judged again.
    case "$newest" in "completed failure "*)
      rq_fid=${newest##* }
      if grep -qxF "$sha $rq_fid" "$S/requeue_ignored.txt" 2>/dev/null; then newest=""
      elif [ "$(git ls-remote origin "refs/requeue/$name" | cut -f1)" = "$sha" ]; then
        echo "$sha $rq_fid" >> "$S/requeue_ignored.txt"; git push -q origin --delete "refs/requeue/$name" 2>/dev/null
        awk -F'\t' -v OFS='\t' -v s="=$sha" 'index($3,s) && $4=="red" {$4="void"} 1' "$TRAINS" > "$TRAINS.rq" && mv "$TRAINS.rq" "$TRAINS"
        log "REQUEUED $name ${sha:0:10}: failed run $rq_fid ignored once (refs/requeue); the next train decides"; newest=""
      fi ;;
    esac
    if [ -z "$green" ] && [ -z "$newest" ]; then   # no own run: the train decides
      t=$(train_of "$sha"); tst=${t##*$'\t'}
      case "$tst" in
        green) green="train ${t%%$'\t'*}" ;;
        running|dbcheck|dbgreen|dbpar|dbok) continue ;;   # 21 Dec: dbpar/dbok = parallel db row; 13 Dec: a db-preview in flight counts as running (no second train)
        red) # 13 Dec: a re-readied item whose one-member train was red: judge that run against int's recent red sets
          tid=$(awk -F'\t' -v s="$sha" 'index($3,"="s) && $4=="red" {print $1}' "$TRAINS" | tail -1)
          rs=$(int_redset)
          if [ -n "$tid" ] && [ -f "$rs" ] && [ -z "$(comm -23 <(red_ids "$tid") "$(base_redset "$sha")")" ]; then
            green="$tid (train, on debt)"; { grep -q "GREEN-ON-DEBT $name ${sha:0:10}" "$LOG" || log "GREEN-ON-DEBT $name ${sha:0:10}: train run $tid fails only on int's recent reds"; }
          elif [ -n "$tid" ] && [ -f "$rs" ] && gap_retrain_ok "$sha" "$tid"; then gap_retrain_do "$name" "$sha" "$tid"; continue
          elif [ -n "$tid" ] && [ -f "$rs" ]; then
            # 18 Dec: a red train not on debt BLOCKS with its reason; it was skipped silently (#5002, 40 min)
            move "$ref" "refs/blocked/$name" "$sha"; log "BLOCKED $name ${sha:0:10}: train run $tid red beyond int's debt ($(comm -23 <(red_ids "$tid") "$(base_redset "$sha")" | head -2 | tr '\n' ';' | cut -c1-160))"; continue
          else continue; fi ;;   # int's red set not measured yet: wait
        *) echo "$name=$sha" >> "$S/train_candidates"; continue ;;
      esac
    fi
    if [ -z "$green" ]; then
      case "$newest" in
        "") continue ;;   # no own run yet (the train decides above): never merge without a green verdict
        completed\ failure*)
            # A recorded failed run (also for a re-ready at the same sha) is judged against int's red set too.
            rs=$(int_redset); fid=${newest##* }
            if [ -f "$rs" ] && [ -z "$(comm -23 <(red_ids "$fid") "$(base_redset "$sha")")" ]; then
              { grep -q "GREEN-ON-DEBT $name ${sha:0:10}" "$LOG" || log "GREEN-ON-DEBT $name ${sha:0:10}: run $fid fails only on int's own red set"; }; green="$fid (on debt)"
            elif [ ! -f "$rs" ]; then continue   # int's set not measured yet: wait, don't block
            elif gap_retrain_ok "$sha" "$fid"; then gap_retrain_do "$name" "$sha" "$fid"; continue
            else move "$ref" "refs/blocked/$name" "$sha"; log "BLOCKED $name ${sha:0:10}: quality run $fid ${newest#completed }"; continue; fi ;;
        completed\ cancelled*|completed\ timed_out*)
            move "$ref" "refs/blocked/$name" "$sha"; log "BLOCKED $name ${sha:0:10}: quality run ${newest##* } ${newest#completed }"; continue ;;
        *) continue ;;
      esac
    fi
    N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)
    I=origin/int/v3-r$N
    # migration order: the item's new migrations must continue int without a gap
    latest=$(git ls-tree --name-only "$I" supabase/migrations/ | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n | tail -1)
    mine=$(git diff --name-only --diff-filter=A "$(git merge-base "$I" "$sha")" "$sha" -- 'supabase/migrations/*.sql' | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n | tr '\n' ' ')
    exp=$(( $(num10 "$latest" wait_latest || echo -1) + 1 )); ok=1
    for m in $mine; do git cat-file -e "$I:supabase/migrations/" 2>/dev/null; ls_int=$(git ls-tree --name-only "$I" supabase/migrations/ | grep -c "/${m}_"); [ "$ls_int" -gt 0 ] && continue; [ "$(num10 "$m" wait_mine || echo -1)" = "$exp" ] && exp=$((exp+1)) || ok=0; done
    # 12 Dec: a migration gap is not a fault: the item stays READY with its green run and merges as soon as the lower
    # numbers land (logged once). Blocking it made lanes re-ready by hand and re-run CI for nothing.
    [ $ok = 1 ] || { grep -q "WAITING $name ${sha:0:10}" "$LOG" || log "WAITING $name ${sha:0:10}: green; migration(s) $mine wait for int r$N to reach $(( $(num10 "$latest" wait_msg || echo -1) + 1 ))…"; continue; }
    git push -q origin "$sha:refs/heads/queue/$name" 2>/dev/null
    msg="$(git log -1 --format=%s "$sha") [queue: ${name}, green run $green]"
    out=$(TREE_CHECK="$S/tree_check.sh" TC_NAME="$name" TC_RUN="$(echo "$green" | grep -oE '[0-9]{6,}' | head -1)" WANT_SHA="$sha" \
      bash "$S/merge_item_regen.sh" "queue/$name" "$msg" 2>&1 </dev/null | grep -vE 'Updating files'); rc=$?
    tline=$(echo "$out" | grep '^TREE-CHECK' | tail -1); [ -z "$tline" ] || log "$tline"
    hline=$(echo "$out" | grep '^CODE-HEALTH' | tail -1); [ -z "$hline" ] || log "$hline ($name ${sha:0:10})"   # told, not a gate: the rules of the batch decide
    git push -q origin --delete "queue/$name" 2>/dev/null
    if echo "$out" | grep -q '^MERGED'; then
      git push -q origin --delete "refs/blocked/$name" 2>/dev/null   # a stale block of an older sha is moot now
      # 12 Dec: the merged branch itself goes, if its tip is exactly what merged
      [ "$(git ls-remote origin "refs/heads/$name" | cut -f1)" = "$sha" ] && git push -q origin --delete "$name" 2>/dev/null && log "DELETED branch $name (merged)"
      # 12 Dec (lane C's two-reds analysis, option c): an int repair just landed, so every item blocked on a failed run
      # while int was red goes back to READY by itself; a genuinely red item just reds once more on its own.
      case "$name" in fix/int-*|fix/master-*)
        git ls-remote origin 'refs/blocked/*' | while read -r bs br; do bn=${br#refs/blocked/}
          git ls-remote origin "refs/ready/$bn" | grep -q . && continue
          grep -q "BLOCKED $bn ${bs:0:10}: quality run" "$LOG" || continue
          git push -q origin "$bs:refs/ready/$bn" 2>/dev/null && git push -q origin --delete "$br" 2>/dev/null && log "RE-READY $bn ${bs:0:10}: int repaired by $name"
        done ;;
      esac
      move "$ref" "refs/merged/$name" "$sha"; log "MERGED $name ${sha:0:10} → $(echo "$out" | grep '^MERGED' | tail -1 | cut -c8-) (run $green)"
      changed=$(git diff --name-only "$(git merge-base "$I" "$sha")" "$sha")
      if echo "$changed" | grep -qE '^(test/lint/|docs/design/CODE_HEALTH|supabase/migrations/)' \
         && [ "$(gh run list --workflow quality.yml --branch "int/v3-r$N" --json status --jq '[.[]|select(.status!="completed")]|length')" = 0 ]; then
        : # 13 Dec (CI policy): no full int run after a merge; the batch PR run measures int
      fi
    elif merge_retry "$name" "$sha" "$out"; then :
    elif echo "$tline" | grep -q '^TREE-CHECK LATE'; then :   # stays READY for the next int
    elif echo "$tline" | grep -q '^TREE-CHECK NO VERDICT'; then tree_unsure "$name" "$sha"
    elif echo "$out" | grep -q '^NO ROOM'; then no_room "$name" "$sha"   # 25 Dec: no verdict, no block, the numbers stay
    else
      move "$ref" "refs/blocked/$name" "$sha"; log "BLOCKED $name ${sha:0:10}: merge stopped: $(echo "$out" | tail -2 | tr '\n' ' ')"
    fi
  done
  # Build trains in the BACKGROUND (11 Dec): the pre-gate can wait on the shared test lock for many minutes,
  # and merging green items must never wait for that. One build at a time (pid file).
  bp=$(cat "$S/train_building.pid" 2>/dev/null)
  # Order: lint-checked items first. Unchecked ones only when CI is nearly idle (< 3 runs in flight), so CI never
  # waits on local checks, but a busy CI only ever gets checked items.
  inflight=$(gh run list --limit 40 --json status --jq '[.[]|select(.status!="completed")]|length' 2>/dev/null || echo 9)
  # 12 Dec: a measurement of int that decides the ship runs first; no new train takes runners from it (CI stays busy)
  # only while the Lead marks a ship-deciding measurement (file SHIP_MEASURE holds its run id) — not for routine red-set runs
  if [ -s "$S/SHIP_MEASURE" ]; then
    if [ "$(gh run view "$(cat "$S/SHIP_MEASURE")" --json status --jq .status 2>/dev/null)" = completed ]; then rm -f "$S/SHIP_MEASURE"; else : > "$S/train_candidates"; fi
  fi
  { while read -r c; do grep -q "^${c#*=}	pass" "$S/checked.tsv" 2>/dev/null && echo "$c"; done < "$S/train_candidates"
    [ "${PREGATE_ONLY:-0}" = 0 ] && while read -r c; do grep -q "^${c#*=}	" "$S/checked.tsv" 2>/dev/null || echo "$c"; done < "$S/train_candidates"
  } > "$S/train_order"
  # 12 Dec: the item that carries int's NEXT migration number goes first: every later migration waits on it, and
  # name order (feat/ before fix/) starved fix/4938-currency-digits (1155) behind newer feat/ items for hours.
  nI=origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)
  nx=$(( $(num10 "$(git ls-tree --name-only "$nI" supabase/migrations/ | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n | tail -1)" next_int || echo -1) + 1 ))
  { while read -r c; do git diff --name-only --diff-filter=A "$(git merge-base "$nI" "${c#*=}" 2>/dev/null)" "${c#*=}" -- supabase/migrations/ 2>/dev/null | grep -q "/${nx}_" && echo "$c"; done < "$S/train_order"
    cat "$S/train_order"; } | awk '!seen[$0]++' > "$S/train_order.n" && mv "$S/train_order.n" "$S/train_order"
  # 14 Dec: names matching a line of PRIORITY_ITEMS go first and run in a train of their own.
  if [ -s "$S/PRIORITY_ITEMS" ]; then
    { grep -E -f "$S/PRIORITY_ITEMS" "$S/train_order"; cat "$S/train_order"; } | awk '!seen[$0]++' > "$S/train_order.n" && mv "$S/train_order.n" "$S/train_order"
  fi
  # An int repair (fix/int-* or fix/master-*) always goes first: every other run fails until it lands.
  { grep -E "^fix/(int|master)-" "$S/train_order"; cat "$S/train_order"; } | awk '!seen[$0]++' > "$S/train_order.n" && mv "$S/train_order.n" "$S/train_order"
  # HOLD must filter BEFORE head -TRAIN_MAX, or a held line whose repair is not first never moves (12 Dec, 50 min lost).
  [ -f "$S/HOLD" ] && { grep "^$(cat "$S/HOLD")=" "$S/train_order" > "$S/train_order.h"; mv "$S/train_order.h" "$S/train_order"; }
  if [ -s "$S/train_order" ] && ! { [ -n "$bp" ] && kill -0 "$bp" 2>/dev/null; }; then
    ( compose_train | while read -r line; do [ -n "$line" ] && build_train $line </dev/null; done ) &
    echo $! > "$S/train_building.pid"
  fi
  hold_pass
  # release held migration numbers that int now has
  N=$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)
  git ls-remote origin 'refs/mig/*' | while read -r _ ref; do
    n=${ref#refs/mig/}; git ls-tree --name-only "origin/int/v3-r$N" supabase/migrations/ | grep -q "/${n}_" && git push -q origin --delete "$ref" 2>/dev/null && log "RELEASED number $n (on int)" && { bash ~/.claude/lead-tools/restack_ping.sh "$n" "$N" </dev/null || true; } && \
      git ls-remote origin "refs/migby/$n/*" | cut -f2 | while read -r o; do git push -q origin --delete "$o" 2>/dev/null; done
  done
  # prune merged markers older than 2 days
  git ls-remote origin 'refs/merged/*' | while read -r sha ref; do
    [ $(( $(date +%s) - $(git log -1 --format=%ct "$sha" 2>/dev/null || echo 0) )) -gt 172800 ] && git push -q origin --delete "$ref" 2>/dev/null
  done
  nap "$seenmarks"
done
