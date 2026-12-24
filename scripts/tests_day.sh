#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The day the tests believe in.
#
# A test with a fixed day in it, or one that books for a tomorrow that is
# closed, is green until a certain day and red for everybody on it. The nightly
# run therefore believes it is two weeks later, and any other day can be asked
# for by hand, so such a test is named while there is time to repair it.
#
#   TESTS_DAY="+14 days 23:20"   or "2027-01-01 08:30": what GNU date reads, in
#                                UTC. Empty is today.
#
#   scripts/tests_day.sh flutter ARGUMENTS
#       The app's tests. Only their processes believe in the day (libfaketime):
#       the machine keeps its own, and a wait takes as long as ever.
#   scripts/tests_day.sh machine COMMAND
#       COMMAND with the machine's clock on that day, for the database tests:
#       their server runs in a container and reads no other clock. For minutes
#       only, because the runner judges its own tokens by this clock; the right
#       time comes back whatever COMMAND answers.
#   scripts/tests_day.sh day
#       The day in words, for the summary of a run.
set -euo pipefail

day=${TESTS_DAY:-}
verb=${1:?usage: scripts/tests_day.sh flutter|machine|day [what to run]}
shift

# Seconds since 1970 of the day the tests believe in.
believed() { date -u -d "$day" +%s; }

# That day in words.
in_words() { date -u -d "@$1" '+%-d %B %Y, %H:%M UTC'; }

case "$verb" in
  day)
    in_words "$(believed)"
    ;;
  flutter)
    [ -n "$day" ] || exec flutter test "$@"
    command -v faketime > /dev/null || sudo apt-get install -y -qq faketime >&2
    target=$(believed)
    ahead=$((target - $(date -u +%s)))
    [ "$ahead" -lt 0 ] || ahead=+$ahead
    echo "the tests believe it is $(in_words "$target")" >&2
    exec faketime --exclude-monotonic -f "$ahead" flutter test "$@"
    ;;
  machine)
    [ -n "$day" ] || exec "$@"
    # The seconds since the machine started go on whatever its clock says, so
    # they tell what the right time is afterwards.
    running() { cut -d. -f1 "${UPTIME_FILE:-/proc/uptime}"; }
    target=$(believed)
    began=$(date -u +%s)
    began_at=$(running)
    trap 'sudo date -u -s "@$((began + $(running) - began_at))" > /dev/null' EXIT
    # Nothing may set the clock right while the tests run.
    sudo timedatectl set-ntp false 2> /dev/null || true
    sudo systemctl stop chrony systemd-timesyncd 2> /dev/null || true
    sudo date -u -s "@$target" > /dev/null
    echo "the tests believe it is $(in_words "$target")"
    "$@"
    ;;
  *)
    echo "tests_day.sh: $verb is neither flutter, machine nor day" >&2
    exit 2
    ;;
esac
