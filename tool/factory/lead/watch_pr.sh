#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# watch_pr.sh PR — waits for every check; says NO_CHECKS after 15 min without any (raised 7 Dec: checks on a pushed head can take >6 min to register) (2 Dec: a GitHub outage went unseen 45 min).
# watch_pr.sh PR N: until v4 batch N does not wait for the installer jobs dmg and msi (owner, 23 Dec) once every other check
# has passed and its browser walk is green. An installer job that failed still counts as red.
PR=${1:?pr}; N=${2:-}; S=$(cd "$(dirname "$0")" && pwd)
z=0
installers_only() {
  [ -n "$N" ] && grep -q "WALK GREEN batch $N " "$S/walk_batch.log" 2>/dev/null || return 1
  [ "$(gh pr checks "$PR" --json name,bucket --jq 'all(.[]; .bucket=="pass" or .bucket=="skipping" or ((.name=="dmg" or .name=="msi" or .name=="attach") and (.bucket=="pending" or .bucket=="cancel"))) and any(.[]; .bucket=="pending" or .bucket=="cancel") and any(.[]; .name=="quality · report" and .bucket=="pass")' 2>/dev/null)" = true ]
}
for i in $(seq 1 120); do
  n=$(gh pr checks "$PR" --json name -q 'length' 2>/dev/null || echo 0)
  if [ "${n:-0}" -eq 0 ]; then z=$((z+1)); else z=0; fi
  [ "$z" -ge 15 ] && { echo "NO_CHECKS for $z min"; exit 3; }
  s=$(gh pr checks "$PR" --json state -q '[.[].state]|unique|join(",")' 2>/dev/null)
  if [ "${n:-0}" -ge 15 ]; then case "$s" in *PENDING*|*QUEUED*|*IN_PROGRESS*|"") installers_only && break ;; *) break;; esac; fi
  sleep 60
done
gh pr checks "$PR" 2>&1 | awk -F'\t' '{print $2}' | sort | uniq -c
# Asked before the table is read: the table calls a cancelled job "fail".
installers_only && { echo "CHECKS_GREEN, the installer jobs were not waited for"; exit 0; }
gh pr checks "$PR" 2>&1 | grep -E '	fail' && exit 1
# 21 Dec: green means every check passed or was skipped and the report itself passed. A cancelled check, or one still
# pending when the loop above ran out, is no evidence (batch 230 was merged on a cancelled shard); exit 4 waits for a rerun.
open=$(gh pr checks "$PR" --json name,bucket --jq '[.[]|select(.bucket!="pass" and .bucket!="skipping")|"\(.name): \(.bucket)"] + (if any(.[]; .name=="quality · report" and .bucket=="pass") then [] else ["quality · report: not passed"] end) | join(", ")' 2>/dev/null)
[ -n "$open" ] && { echo "NOT_GREEN $open"; exit 4; }
[ "$(gh pr checks "$PR" --json name --jq length 2>/dev/null || echo 0)" -gt 0 ] || { echo "NOT_GREEN: the checks cannot be read"; exit 4; }
echo CHECKS_GREEN
