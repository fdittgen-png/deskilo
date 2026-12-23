#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# analyze.sh [paths...]: `dart analyze --fatal-infos`, one run at a time on this Mac, across all sessions.
# Why (21 Dec 2026): three whole-repo analyses ran side by side beside a test run. Each holds 0.6 to 1.5 GB, the Mac
# went into swap, every one of them took minutes, and background commands were stopped for lack of memory.
# Run it from the worktree. The exit code is the analyzer's own; 75 means the lock was not free within 20 minutes.
# While you work, name the files you changed: 20 seconds instead of 75 to 114, and it fits beside a small test run.
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
set -u
[[ -f pubspec.yaml ]] || { echo "analyze.sh: no pubspec.yaml in $PWD; run it from the worktree" >&2; exit 2; }
LOCK=${ANALYZE_LOCK_DIR:-/tmp/deskilo-analyze.lock}
waited=0
until mkdir "$LOCK" 2>/dev/null; do
  holder=$(cat "$LOCK/pid" 2>/dev/null)
  # A holder that died without releasing the lock must not block the others.
  if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null; then rm -rf "$LOCK"; continue; fi
  # No pid after a minute: the holder was killed between taking the lock and naming itself.
  if [[ -z "$holder" ]] && (( waited >= 60 )); then rm -rf "$LOCK"; continue; fi
  if (( waited >= 1200 )); then echo "analyze.sh: lock still held by pid ${holder:-?} after 20 min; nothing was analyzed" >&2; exit 75; fi
  (( waited % 60 == 0 )) && echo "analyze.sh: waiting for $(cat "$LOCK/what" 2>/dev/null) (pid ${holder:-?}), ${waited}s" >&2
  sleep 3; waited=$((waited + 3))
done
trap 'rm -rf "$LOCK"' EXIT
echo $$ > "$LOCK/pid"; echo "$PWD" > "$LOCK/what"
start=$SECONDS
# 22 Dec: 4.7 GB from the one memory budget of this Mac, taken after the lock; 75 also means no room.
# 23 Dec: up to 60 named files book 3.6 GB (measured: 20 s, above 3.5 GB for two seconds, 3.8 GB at most). A folder,
# an option or more files count as a whole run.
need=4700
if (( $# > 0 && $# <= 60 )); then
  need=3600
  for path in "$@"; do [[ "$path" == *.dart ]] || { need=4700; break; }; done
fi
python3 "$HOME/.claude/lane-tools/ram.py" run analyze "$need" 1200 -- dart analyze --fatal-infos "$@"
status=$?
echo "analyze.sh: exit $status for $PWD (waited ${waited}s, ran $((SECONDS - start))s)" >&2
exit $status
