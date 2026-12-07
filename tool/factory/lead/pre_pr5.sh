#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Gate v5 (owner 2 Dec: "the principal objective is efficiency"): the local gate runs only what CI cannot
# replace cheaply. That is generators (CI would only report drift), stale, edge, analyze, i18n and lint, about
# 10-20 min. The test folders are CI's job, run in parallel in about 40 min; lanes ran their touched tests before READY.
# A red CI costs one fix plus one CI run, which is still less than the 60-110 min v3/v4 spent locally on every batch.
# FULL=1 hands over to pre_pr4.sh (batches with a migration, or after a CI red the cheap steps missed).
set -u
SP=${LEAD_TOOLS:-$HOME/.claude/lead-tools}
[ "${FULL:-0}" = 1 ] && exec bash "$SP/pre_pr4.sh" "$@"
ONLY="generators stale edge analyze i18n lint" exec bash "$SP/pre_pr4.sh" "$@"
