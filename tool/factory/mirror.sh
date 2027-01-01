#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# mirror.sh: copies the lane tools of this machine into tool/factory/lane, with the licence line, so the repository holds what
# runs. Run it from a checkout after a tool has changed, read the diff and commit it. PGlite itself is not copied (see README).
set -euo pipefail
from=${LANE_TOOLS:-$HOME/.claude/lane-tools}; to=tool/factory/lane
[[ -d "$to" && -d "$from" ]] || { echo "mirror: run it from a checkout, on the machine with the tools" >&2; exit 2; }
licence='# SPDX-License-Identifier: AGPL-3.0-or-later'
copy() { # <installed name> <name here>
  if grep -q 'SPDX-License-Identifier' "$from/$1" || [[ "$1" == *.txt ]]; then cat "$from/$1" > "$to/$2"
  elif head -1 "$from/$1" | grep -q '^#!'; then { head -1 "$from/$1"; echo "$licence"; tail -n +2 "$from/$1"; } > "$to/$2"
  else { echo "$licence"; cat "$from/$1"; } > "$to/$2"; fi
}
for f in analyze.sh anchor_check.py check.sh contract_merge.py db.py export_look.py since_green.py first_tests.txt lane_map.txt lane_map_picks.py lists.sh merge_int.sh notes_join.py number_only.py \
  issue_queue.py red.py regen.sh rules.py rules_first.txt rules_seconds.txt snapshot_check.py sql_check.sh sql_parse_check.py tests.sh tool_picks.py walk_picks.py word_picks.py provider_hash.dart; do
  copy "$f" "$f"
done
copy preview_parts.sh preview.sh
# the shared memory budget all of them book from, and what a session reads at its start
copy ram.py ram.py
copy session_start.sh session_start.sh
# the guard every Flutter test goes through, and the hook that sends every session to it
hooks=${HOOKS:-$HOME/.claude/hooks}
for f in guarded-flutter-test.sh require_guarded_flutter_test.py; do
  { head -1 "$hooks/$f"; echo "$licence"; tail -n +2 "$hooks/$f"; } > "tool/factory/hooks/$f"
done
mkdir -p "$to/pg/extension"
cp "$from"/pg/*.mjs "$from/pg/platform.sql" "$to/pg/"
cp "$from"/pg/extension/* "$to/pg/extension/"
chmod +x "$to"/*.sh "$to"/db.py
# the scripts of the batches and the one that waits for events: they name the checkout by FACTORY_ROOT here
lead=${LEAD_TOOLS:-$HOME/.claude/lead-tools}
for f in autopilot.sh take_master.sh watch_pr.sh walk_batch.sh day_batch.sh wait_event.sh batch_generated.sh disk_clean.sh; do
  { head -1 "$lead/$f"; echo "$licence"; tail -n +2 "$lead/$f" | sed -E -e 's#^cd ~/orgcowrk #cd "${FACTORY_ROOT:-$HOME/orgcowrk}" #' \
    -e 's#\{REPO_DIR:-#{FACTORY_ROOT:-#' -e 's/ via Fable//; s/Fable, //; s/\(Fable\)/(owner)/' -e 's/ — Lead, 21 Dec \(coordinator, token plan rule 4: events, not ticks\)\./: events, not ticks./'; } > "tool/factory/lead/$f"
  chmod +x "tool/factory/lead/$f"
done
# the merge queue, the merge of one item, the check of the merged commit and the four small scripts they call
for f in merge_queue.sh merge_item_regen.sh tree_check.sh num10.sh gen_run.sh audit_refresh.sh baseline_merge.py; do
  { head -1 "$lead/$f" | grep '^#!' || true; echo "$licence"; sed -E -e '1{/^#!/d;}' -e 's#cd (~|"\$HOME)/orgcowrk"? #cd "${FACTORY_ROOT:-$HOME/orgcowrk}" #g' "$lead/$f"; } > "tool/factory/lead/$f"
  chmod +x "tool/factory/lead/$f"
done
git status --short "$to" tool/factory/lead tool/factory/hooks
