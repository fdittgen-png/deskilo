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
RAM = "python3 ~/.claude/lane-tools/ram.py run"
# The start of a command: a line, a separator or a subshell, then assignments or env/nice/time before the program.
START = r"(?:^|[;&|(\x60\n]|\b(?:then|do|else)\s)\s*(?:(?:\w+=\S*|env|nice|nohup|time|exec)\s+)*(?:[~/]\S*/)?"
# 22 Dec 2026: four panics came from git repacks (17 to 24 GB) beside the analyzer and test runs. Heavy commands now
# share one memory budget, ~/.claude/lane-tools/ram.py.
RULES = [
    (START + r"(?:dart|flutter)\s+analyze\b",
     "A bare analyzer run is blocked on this Mac (3.5 GB each, and several ran at once). From the worktree: "
     "bash ~/.claude/lane-tools/analyze.sh [paths]"),
    (START + r"(?:dart|flutter)\s+(?:pub\s+)?run\s+build_runner\b",
     f"build_runner takes its memory from the budget of this Mac: {RAM} build_runner 3000 -- dart run build_runner build"),
    (START + r"git\s+(?:-[cC]\s+\S+\s+|--?[\w-]+(?:=\S+)?\s+)*(?:gc|repack|maintenance)\b",
     "Git housekeeping is blocked: its repacks took 17 to 24 GB and panicked this Mac four times on 22 Dec 2026. "
     "Only Dev1 (Lead) runs bash ~/.claude/lead-tools/git_tidy.sh"),
    (START + r"flutter\s+build\s+(?:apk|appbundle|ios|ipa|macos)\b",
     "No local app builds on this Mac (owner, 14 Dec 2026): CI builds them."),
]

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
        "at 5 GB, 3 files at a time; exit 99 = killed by the guard, which means "
        "a test is looping, or that there was no room: the last lines say which)."
    )
else:
    reason = next((why for pattern, why in RULES if re.search(pattern, command)), None)
if reason:
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason,
        }
    }))
sys.exit(0)
