#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""PreToolUse(Bash): refuse a bare `flutter test`; it must run under the guard.

Three kernel panics on 2026-10-19 came from flutter_tester processes growing to
20-25 GB each (an endless provider rebuild loop) on this 16 GB Mac. The guard
kills the test tree long before WindowServer starves; see
~/.claude/hooks/guarded-flutter-test.sh.
"""
import json
import re
import sys

GUARD = "~/.claude/hooks/guarded-flutter-test.sh"

try:
    payload = json.load(sys.stdin)
except Exception:
    sys.exit(0)

command = (payload.get("tool_input") or {}).get("command") or ""
if re.search(r"(^|[\s;&|(`])flutter\s+test\b", command) and "guarded-flutter-test.sh" not in command:
    reason = (
        "Bare `flutter test` is blocked on this Mac: a runaway test once grew "
        "flutter_tester to 25 GB and kernel-panicked the machine. Run it as "
        f"`{GUARD} <same flutter test args>` (caps each tester at 3 GB, the run "
        "at 7 GB, 3 files at a time; exit 99 = killed by the guard, which means "
        "a test is looping, not that RAM is short)."
    )
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason,
        }
    }))
sys.exit(0)
