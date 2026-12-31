#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# day_batch.sh N [SHA]: the database tests of batch N on a later day, beside its pull request.
# A test that books "in January" or "for tomorrow" can be green today and red for everybody from a certain day on. The batch
# runs these tests on today's date only. This asks for the same tests on the day DAY_AHEAD days from now, so that such a test
# is named while its batch is still open. The nightly run asks for a day two weeks ahead.
# It runs on a commit of its own with the batch's tree: a run on the batch's own commit would count among the checks of the
# pull request, and the batch would wait for it.
# Last line: DAYS GREEN, DAYS RED with the tests, or DAYS NO VERDICT. Exit 0 green, 1 red, 2 no verdict.
set -u
cd "${FACTORY_ROOT:-$HOME/orgcowrk}" || exit 2
log() { echo "$(date '+%H:%M') $*"; }
K=${1:?batch}
git fetch -q origin
h=${2:-$(git rev-parse -q --verify "origin/int/v3-r$K")}
[ -n "$h" ] || { log "DAYS NO VERDICT batch $K: there is no int/v3-r$K"; exit 2; }
day=$(date -u -v+"${DAY_AHEAD:-45}"d '+%Y-%m-%d 23:20')
b=lane/day-r$K
c=$(git commit-tree "$h^{tree}" -p "$h" -m "database tests of batch $K on a later day") && git push -q origin "$c:refs/heads/$b" 2>/dev/null \
  && gh workflow run db-preview.yml --ref "$b" -f "day=$day" >/dev/null 2>&1 || { log "DAYS NO VERDICT batch $K: it could not be started"; exit 2; }
sleep 20
run=$(gh run list --workflow db-preview.yml --branch "$b" --limit 1 --json databaseId --jq '.[0].databaseId // empty' 2>/dev/null)
[ -n "$run" ] || { log "DAYS NO VERDICT batch $K: no run is listed on $b"; exit 2; }
log "database tests of batch $K on $day UTC started: run $run"
sleep "${FIRST_LOOK:-840}"
s=""
for _ in $(seq 1 8); do
  s=$(gh run view "$run" --json status,conclusion --jq '.status+" "+.conclusion' 2>/dev/null)
  case "$s" in completed*) break ;; esac
  sleep 300
done
git push -q origin --delete "$b" 2>/dev/null
case "$s" in
  "completed success") log "DAYS GREEN batch $K on $day (run $run)"; exit 0 ;;
  "completed failure")
    log "DAYS RED batch $K on $day (run $run): repair the test in the batch that is open now"
    python3 "$HOME/.claude/lane-tools/red.py" "$run" | cut -c1-300 | head -30; exit 1 ;;
  *) log "DAYS NO VERDICT batch $K (run $run): $s"; exit 2 ;;
esac
