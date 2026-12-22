#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The cause of a failed job, out of its raw log (stdin). The end of a log rarely holds it: after the message come the
# tool's summary and the clean-up of the runner. This prints, in the log's own order:
#   - every line that begins with `[!]` and the three after it (fastlane and CocoaPods speak this way);
#   - every `##[error]` line, except "Process completed with exit code", which every failure ends on.
# No such line prints nothing, and that is no error: the caller still has the end of the log.
# Only the last forty lines are kept: the message that ended the job stands after the warnings before it.
set -euo pipefail
esc=$(printf '\033')
sed -E -e "s/${esc}\\[[0-9;]*m//g" -e $'s/\r$//' \
  -e 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z //' |
  awk '
    /^##\[error\]Process completed with exit code/ { next }
    /^\[!\]/ { left = 4 }
    left > 0 { print; left--; next }
    /^##\[error\]/ { print }
  ' | tail -n 40 | cut -c1-400
