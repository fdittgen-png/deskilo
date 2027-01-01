#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Made-up days of a business that sells, orders, delivers, credits, buys and pays: a seed gives some hundred steps in any
# order, some sent twice and some broken off before or after the server wrote. After each step the statements, the bills, the
# shelf and the checks of the app must say what the days wrote down themselves, and every tenth step the journal, the VAT
# return and the overview too. At the end faults are put in on purpose, and each must be found (#5180, row 3).
#
#   scripts/made_up_days_check.sh DATABASE_URL              the same few days on every merge, new ones in the nightly run
#   scripts/made_up_days_check.sh DATABASE_URL SEED [STEPS] the days of one seed, with every step
#
# One session and one transaction that is rolled back: nothing stays in the database. A red night names its seed; the same
# seed gives the same days again. The days stand in scripts/made_up_days/days.sql; scripts/made_up_days/compose.py puts the
# businesses of three_businesses.sql before them.
set -euo pipefail
url=${1:?usage: made_up_days_check.sh DATABASE_URL [SEED [STEPS]]}
here=$(dirname "${BASH_SOURCE[0]}")
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

if [ -n "${2:-}" ]; then
  seeds=$2 steps=${3:-300}
elif [ "${GITHUB_EVENT_NAME:-}" = schedule ]; then
  first=$(( $(date -u +%s) / 86400 * 10 )) steps=300
  seeds=$(seq "$first" $((first + 9)))
else
  seeds='1 2' steps=150
fi

bad=0
for seed in $seeds; do
  python3 "$here/made_up_days/compose.py" "$seed" "$steps" > "$work/days.sql"
  if ! psql "$url" -X -q -v ON_ERROR_STOP=1 -f "$work/days.sql" > "$work/said" 2>&1; then
    echo "::error::the days of seed $seed stopped"; tail -5 "$work/said"; bad=1; continue
  fi
  [ -z "${2:-}" ] || sed -n '/^1 /,$p' "$work/said"
  last=$(grep "^seed $seed: " "$work/said" || true)
  if [ -z "$last" ] || grep -qE '^(FOUND|MISSED) ' "$work/said" || [[ "$last" != *' 0 refused, 0 differences' ]]; then
    echo "::error::the days of seed $seed: ${last:-no last line}"
    grep -E '^(FOUND|MISSED) |: ERR ' "$work/said" | head -10 || true
    echo "again: scripts/made_up_days_check.sh DATABASE_URL $seed $steps"; bad=1; continue
  fi
  echo "$last, $(grep -c '^planted ' "$work/said") faults put in and found"
done
exit "$bad"
