#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# walk_batch.sh N [SHA]: the browser walk of batch N, beside its pull request and never in its way.
# walk_batch.sh --report RUN: only says what a finished walk found.
# 23 Dec (coordinator): batch 254 took a fault to master that only the walk can see (with a screen reader on, the browser
# lost what was typed into a search box); the walk of the night would have found it the next morning. The autopilot starts
# this in the background when it opens a batch.
# It walks a commit of its own with the batch's tree: a run on the batch's own commit would count among the checks of the
# pull request, and the batch would wait for it.
# Last line: WALK GREEN, or WALK RED with the first step of each journey that failed twice. Exit 0 green, 1 red, 2 no verdict.
set -u
cd "${FACTORY_ROOT:-$HOME/orgcowrk}" || exit 2
log() { echo "$(date '+%H:%M') $*"; }
# What the walk found: each journey that failed twice, with its first failed step, and each journey that left a record which
# belongs to one of another business, in whichever attempt.
found() {
  local d; d=$(mktemp -d "${TMPDIR:-/tmp}/walk.XXXX")
  gh run download "$1" -D "$d" -p 'browser-walk-result-*' >/dev/null 2>&1
  python3 -I - "$d" <<'E'
import glob, json, sys
red = []
for f in sorted(glob.glob(sys.argv[1] + '/**/*.json', recursive=True)):
    try: r = json.load(open(f))
    except ValueError: continue
    if f.endswith('.links.json'):
        red += [f.split('/')[-1][:-len('.links.json')] + ': rows of another business: ' + x for x in r.get('faults', [])]
    elif '-again-' in f and isinstance(r, dict) and r.get('red'): red.append('%s: %s' % (r.get('journey'), str(r.get('note'))[:200]))
print('\n'.join('   ' + x for x in red) or '   no journey names a step: read the run')
E
  rm -rf "$d"
}
if [ "${1:-}" = --report ]; then found "${2:?run}"; exit 0; fi
K=${1:?batch}
git fetch -q origin
h=${2:-$(git rev-parse -q --verify "origin/int/v3-r$K")}
[ -n "$h" ] || { log "WALK NO VERDICT batch $K: there is no int/v3-r$K"; exit 2; }
# 24 Dec: the workflow refuses to start while Paris is a day ahead of the server, now or in an hour (in winter from 23:00 to
# 01:00 Paris). A batch opened then has its walk after that.
other_day() {
  local at=${1:-$(date +%s)} s
  for s in 0 3600; do
    [ "$(TZ=Europe/Paris date -r $((at + s)) +%F)" = "$(date -u -r $((at + s)) +%F)" ] || return 0
  done
  return 1
}
other_day && log "walk of batch $K waits: in Paris it is another day than on the server"
while other_day; do sleep 120; done
b=lane/walk-r$K
c=$(git commit-tree "$h^{tree}" -p "$h" -m "browser walk of batch $K") && git push -q origin "$c:refs/heads/$b" 2>/dev/null \
  && gh workflow run browser-walk.yml --ref "$b" >/dev/null 2>&1 || { log "WALK NO VERDICT batch $K: it could not be started"; exit 2; }
sleep 20
run=$(gh run list --workflow browser-walk.yml --branch "$b" --limit 1 --json databaseId --jq '.[0].databaseId // empty' 2>/dev/null)
[ -n "$run" ] || { log "WALK NO VERDICT batch $K: no run is listed on $b"; exit 2; }
log "walk of batch $K started: run $run"
sleep 1380 # it takes 25 to 30 minutes
s=""
for _ in $(seq 1 12); do
  s=$(gh run view "$run" --json status,conclusion --jq '.status+" "+.conclusion' 2>/dev/null)
  case "$s" in completed*) break ;; esac
  sleep 300
done
git push -q origin --delete "$b" 2>/dev/null
case "$s" in
  "completed success") log "WALK GREEN batch $K (run $run)"; exit 0 ;;
  "completed failure")
    f=$(found "$run")
    # no journey failed twice and no record is wrong: the run ended before it walked, which says nothing about the app
    case "$f" in
      *"no journey names a step"*) log "WALK NO VERDICT batch $K (run $run): no journey failed twice, read the run"; exit 2 ;;
    esac
    log "WALK RED batch $K (run $run): repair it in the batch that is open now"; echo "$f"; exit 1 ;;
  *) log "WALK NO VERDICT batch $K (run $run): $s"; exit 2 ;;
esac
