#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# watch_pr.sh PR — waits for every check; says NO_CHECKS after 6 min without any (2 Dec: a GitHub outage went unseen 45 min).
PR=${1:?pr}
for i in $(seq 1 120); do
  n=$(gh pr checks "$PR" --json name -q 'length' 2>/dev/null || echo 0)
  [ "${n:-0}" -eq 0 ] && [ "$i" -ge 6 ] && { echo "NO_CHECKS after $i min"; exit 3; }
  s=$(gh pr checks "$PR" --json state -q '[.[].state]|unique|join(",")' 2>/dev/null)
  if [ "${n:-0}" -ge 15 ]; then case "$s" in *PENDING*|*QUEUED*|*IN_PROGRESS*|"") ;; *) break;; esac; fi
  sleep 60
done
gh pr checks "$PR" 2>&1 | awk -F'\t' '{print $2}' | sort | uniq -c
gh pr checks "$PR" 2>&1 | grep -E '	fail' && exit 1
echo CHECKS_GREEN
