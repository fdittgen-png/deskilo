#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# take_master.sh K: batch K is merged only when its checks ran with the newest master in it (owner, 1 January 2027).
# It merges origin/master into int/v3-rK when that lacks it, and int/v3-rK into int/v3-r(K+1) when that lacks it:
# after_merge.sh needs the merged head of batch K inside batch K+1.
# Exit 0: both hold already, batch K may be merged. 10: something was pushed, so the checks have to run again.
# 1: a merge has conflicts and nothing of it was pushed; the Lead resolves it. 2: git or the network failed.
set -u
K=${1:?batch}; N=$((K+1)); MS=${MS:-v3}
cd "${FACTORY_ROOT:-$HOME/orgcowrk}" || exit 2
has() { git rev-parse -q --verify "origin/$1" >/dev/null; }
into() { # BRANCH WHAT MESSAGE: a branch that moves while this is written is read again, three times
  local b=$1 what=$2 m=$3 w ok
  for _ in 1 2 3; do
    git fetch -q origin || return 2
    git merge-base --is-ancestor "$what" "origin/$b" && return "$pushed"
    w=$(mktemp -d "${TMPDIR:-/tmp}/take_master.XXXX") && rmdir "$w" && git worktree add -q --detach "$w" "origin/$b" || return 2
    if ! git -C "$w" merge -q --no-edit -m "$m" "$what" >/dev/null 2>&1; then
      echo "$what does not merge cleanly into $b: $(git -C "$w" diff --name-only --diff-filter=U | head -5 | tr '\n' ' ')"
      git worktree remove --force "$w"; return 1
    fi
    git -C "$w" push -q origin "HEAD:refs/heads/$b" 2>/dev/null; ok=$?
    git worktree remove --force "$w"
    [ $ok = 0 ] && { git fetch -q origin; echo "$b took in $what, now $(git rev-parse --short=10 "origin/$b")"; return 10; }
    sleep "${AM_WAIT:-5}"
  done
  echo "$b moved three times while it was written"; return 2
}
git fetch -q origin || exit 2
has "int/$MS-r$K" || { echo "no int/$MS-r$K"; exit 2; }
pushed=0
into "int/$MS-r$K" origin/master "merge master into batch $K: its checks run with the newest master"; rc=$?
case $rc in 0 | 10) pushed=$rc ;; *) exit $rc ;; esac
has "int/$MS-r$N" || exit "$pushed"
into "int/$MS-r$N" "origin/int/$MS-r$K" "merge batch $K into batch $N"
