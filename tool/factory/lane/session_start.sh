#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# session_start.sh Coordinator1|Dev1|Dev2|Dev3|Dev4: everything a DesKilo session needs to know at its start, in one answer:
# memory and disk, the two background programs, the queue, the numbers in use, the role's worktrees and its handoff.
# Read-only: it starts, stops and changes nothing. The skills deskilo-coordinator, deskilo-lead and deskilo-lane call it.
# One call replaces about ten; each reply of a session reads its whole context again.
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
set -u
role=${1:-}; T=$HOME/.claude/lane-tools; L=$HOME/.claude/lead-tools
repo=${FACTORY_ROOT:-$HOME/orgcowrk}; mem=$HOME/.claude/projects/$(echo "$repo" | tr '/' '-')/memory
case "$role" in
  Coordinator1) hand=handoff-coordinator1.md ;;
  Dev1) hand=handoff-lead-dev1-2026-12-19.md ;;
  Dev2) hand=handoff-lane-c-2026-12-19-reboot.md ;;
  Dev3) hand=handoff-a7-4051-walks.md ;;
  Dev4) hand=handoff-b5-2026-12-19.md ;;
  *) echo "use: session_start.sh Coordinator1|Dev1|Dev2|Dev3|Dev4" >&2; exit 2 ;;
esac
cd "$repo" || exit 2
echo "== $role, $(date '+%d %b %H:%M %Z') = $(TZ=Europe/Paris date '+%H:%M') Paris"
echo "== memory and disk (nothing under this line = in order)"
python3 "$T/ram.py" check 2>&1
python3 "$T/ram.py" status 2>&1 | head -12
df -h "$HOME" | awk 'NR==2{print "disk free: "$4}'
echo "== background programs"
for p in merge_queue.sh autopilot.sh; do
  id=$(pgrep -f "lead-tools/$p" | head -1); echo "$p: ${id:-NOT RUNNING}"
done
echo "== refs: ready, blocked, numbers in use, int"
refs=$(git ls-remote origin 'refs/ready/*' 'refs/blocked/*' 'refs/migby/*' 'refs/mighold/*' 'refs/heads/int/*' 'refs/heads/milestone/*' 2>&1)
echo "${refs:-none}" | awk '{print substr($1,1,10), $2}'
echo "== what can start now, in the order of #3542 (contradictions in the queue: issue_queue.py)"
python3 "$T/issue_queue.py" --next 2>&1
echo "== last lines of the queue"
grep -E 'MERGED|BLOCKED|RED|RELEASED|FAIL' "$L/merge_queue.log" 2>/dev/null | tail -8 | cut -c1-170
echo "== worktrees (state, branch)"
for w in "$HOME"/deskilo-wt/*/; do
  b=$(git -C "$w" branch --show-current 2>/dev/null) || continue
  n=$(git -C "$w" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  echo "$(basename "$w"): ${b:-no branch}, $n uncommitted, last commit $(git -C "$w" log -1 --format=%cr 2>/dev/null)"
done
if [ "$role" = Coordinator1 ]; then
  echo "== last efficiency lines"; tail -3 "$L/efficiency_log_2026-12-18.md" | cut -c1-900
fi
if [ "$role" = Dev1 ]; then
  echo "== restart notes (top)"; head -25 "$L/restart-after-update.md" | cut -c1-500
fi
echo "== handoff: $mem/$hand"
if [ -f "$mem/$hand" ]; then head -60 "$mem/$hand" | cut -c1-700; else echo "no handoff yet"; fi
