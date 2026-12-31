#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Usage: batch_generated.sh N   (started by autopilot.sh when batch N opens)
# Runs every generator on the integration branch of batch N and says in one line whether a generated file is out of date.
# It commits nothing: the Lead reads the difference and repairs it. The word FAILED ends wait_event.sh.
n=$1; wt=${GEN_WT:-$HOME/deskilo-wt/4439-pay}; tools=$HOME/.claude/lane-tools
say() { echo "$(date +%H:%M) $*"; }
bad() { say "GENERATED CHECK FAILED batch $n: $*"; exit 1; }
# The worktree is shared with the checks of the Lead and with after_merge.sh: wait until no other program stands in it.
# Asked from outside the worktree, so that this script and lsof do not count themselves.
cd / || exit 1
i=0; while lsof -a -d cwd -Fn 2>/dev/null | grep -qE "^n$wt(/|\$)"; do
  i=$((i + 1)); [ "$i" -gt 60 ] && bad "the worktree was in use for 20 minutes"; sleep 20; done
cd "$wt" || bad "no worktree $wt"
[ -z "$(git status --porcelain)" ] || bad "the worktree has uncommitted changes"
python3 "$tools/ram.py" take regen 900 $$ 900 >/dev/null || bad "no memory, no verdict"
git fetch -q origin "int/v3-r$n" && git checkout -q --detach FETCH_HEAD || bad "int/v3-r$n is not there"
flutter pub get --offline >/dev/null 2>&1; git checkout -q pubspec.lock
red=""
for t in build_arb build_l10n build_dk_codes l10n_audit recorder_vocabulary build_surface_manifest dependency_map build_user_guide build_help build_guide_site build_instance; do
  dart run "tool/$t.dart" >/dev/null 2>&1 || red="$red $t"; done
changed=$(git status --porcelain | awk '{print $2}' | tr '\n' ' ')
dart run tool/code_health.dart --check >/dev/null 2>&1 || red="$red code_health"
# The tree was clean before, so what differs now came from the generators; only these files are put back.
[ -z "$changed" ] || { git clean -fdq -- $changed; git checkout -q -- .; }
[ -z "$red" ] || bad "these stopped:$red"
[ -z "$changed" ] || bad "out of date: $changed"
say "generated files of batch $n are up to date"
