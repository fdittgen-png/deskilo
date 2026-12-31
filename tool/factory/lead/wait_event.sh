#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# wait_event.sh: events, not ticks. Run it as a background command; it
# ends at the first thing that needs a hand and prints only that, else after WAIT_MAX (55) minutes with "TIMEOUT".
#   - a new line in merge_queue.log or autopilot.out matching the patterns below. "New" = after the cursors log_since.sh
#     keeps, so a line written between two waits is not lost. Run log_since.sh BEFORE starting the next wait.
#   - a dead daemon, disk under DISK_MIN (10) GB, anything ram.py check finds (memory short, git repacking by itself)
#   - a stalled chain head: a higher migration number is claimed, and the item holding int's next number has been in no
#     active train for STALL_MIN (20) minutes (blocked, withdrawn or never built)
# conflict_watch.sh runs every 15 min here, because it is what writes the CONFLICT-AHEAD lines.
set -u
S=${LEAD_TOOLS:-$HOME/.claude/lead-tools}; . "$HOME/.claude/lead-tools/num10.sh"
LOG=$S/merge_queue.log; AO=$S/autopilot.out; STALL=$S/chain_stall.txt
WALK=${WALK_LOG:-$S/walk_batch.log}
QPAT=' BLOCKED |TRAIN RED|TRAIN VOID|SPEC-STACK (RED|CANCELLED)|-AHEAD |DIRECT-MERGE FAILED|RENUMBER-UNEXPECTED|RESTACK-(PING|NOOWNER)|GAP-RETRAIN|train build failed|TRAIN build failed|TRAIN skips|ratchet would rise|QUEUE DIED'
APAT='^[0-9]{2}:[0-9]{2} .*(OPENED batch|RED batch|UNTRUSTED|FAILED|create failed|EMPTY PR BODY|does not merge cleanly|AFTER_MERGE)'
cd "${FACTORY_ROOT:-$HOME/orgcowrk}" || exit 2
new() { # $1 file, $2 cursor file → the lines after the cursor
  local t f; t=$(wc -l < "$1" | tr -d ' '); f=$(cat "$2" 2>/dev/null || echo "$t"); [ "$f" -gt "$t" ] && f=0
  [ "$t" -gt "$f" ] && tail -n +"$((f + 1))" "$1"; }
stalled() { # prints one line once the chain head has stood still for STALL_MIN minutes
  local refs n next held item sha since now
  refs=$(git ls-remote origin 'refs/mig/*' 'refs/migby/*' 'refs/ready/*' 'refs/heads/int/v3-r*' 2>/dev/null) || return
  n=$(echo "$refs" | sed -n 's#.*refs/heads/int/v3-r##p' | sort -n | tail -1); [ -n "$n" ] || return
  git fetch -q origin "refs/heads/int/v3-r$n:refs/remotes/origin/int/v3-r$n" 2>/dev/null
  next=$(( $(num10 "$(git ls-tree --name-only "origin/int/v3-r$n" supabase/migrations/ | sed 's#.*/##' | grep -oE '^[0-9]+' | sort -n | tail -1)" we_next || echo -1) + 1 ))
  held=$(echo "$refs" | sed -n 's#.*refs/mig/##p' | awk -v n="$next" '$1+0 > n' | wc -l | tr -d ' ')
  [ "$held" -gt 0 ] || { rm -f "$STALL"; return; }                 # nothing waits behind the head
  item=$(echo "$refs" | sed -n "s#.*refs/migby/$next/##p" | head -1)
  # migby flattens the first slash of the item name to "_"
  sha=$(echo "$refs" | awk -v r="refs/ready/${item/_//}" '$2==r{print $1}')
  if [ -n "$sha" ] && awk -F'\t' '$4 ~ /^(running|dbcheck|dbpar|dbok|dbgreen)$/{print $3}' "$S/trains.tsv" | tr ',' '\n' | grep -qF "=$sha"; then rm -f "$STALL"; return; fi
  now=$(date +%s)
  [ "$(cut -d' ' -f1 "$STALL" 2>/dev/null)" = "$next" ] || echo "$next $now" > "$STALL"
  since=$(cut -d' ' -f2 "$STALL")
  [ $((now - since)) -ge $(( ${STALL_MIN:-20} * 60 )) ] || return
  local st="not ready"; [ -n "$sha" ] && st="ready at ${sha:0:10} but in no train"
  echo "CHAIN HEAD $next (${item:-no holder}) stands still for $(( (now - since) / 60 )) min: $st, $held number(s) wait behind it"
  echo "$next $now" > "$STALL"                                    # said once per STALL_MIN, not on every restart
}
end=$(( $(date +%s) + ${WAIT_MAX:-55} * 60 )); i=0
while :; do
  out=$(new "$LOG" "$S/log_cursor.txt" | grep -vE '^[0-9]{2}:[0-9]{2} Lead:|NOT BLOCKED' | grep -E "$QPAT"; new "$AO" "$S/autopilot_cursor.txt" | grep -E "$APAT" | sed 's/^/AUTOPILOT /')
  # 23 Dec: the browser walk of each batch (walk_batch.sh, started by the autopilot) ends in a log of its own
  w=$(new "$WALK" "$S/walk_cursor.txt" 2>/dev/null | grep -E '(WALK|DAYS) (GREEN|RED|NO VERDICT)'); [ -n "$w" ] && { out="$out
$w"; [ "${DRY:-0}" = 1 ] || wc -l < "$WALK" | tr -d ' ' > "$S/walk_cursor.txt"; }
  for d in merge_queue autopilot; do pgrep -f "bash .*/$d.sh" >/dev/null || out="$out
DAEMON DOWN $d.sh"; done
  g=$(df -g / | awk 'NR==2{print $4}'); [ "$g" -lt "${DISK_MIN:-10}" ] && out="$out
DISK $g GB free"
  out="$out
$(python3 "$HOME/.claude/lane-tools/ram.py" check)"
  if [ "${NO_REMOTE:-0}" != 1 ]; then
    [ $((i % 10)) = 0 ] && out="$out
$(stalled)"
    [ $((i % 30)) = 15 ] && { bash "$HOME/.claude/lead-tools/conflict_watch.sh"; bash "$HOME/.claude/lead-tools/disk_clean.sh"; } >/dev/null 2>&1
  fi
  out=$(echo "$out" | sed '/^$/d' | cut -c1-300)
  [ -n "$out" ] && { echo "$out"; exit 0; }
  [ "$(date +%s)" -ge "$end" ] && { echo "TIMEOUT ${WAIT_MAX:-55} min: nothing needs a hand"; exit 0; }
  i=$((i + 1)); sleep "${WAIT_POLL:-30}"
done
