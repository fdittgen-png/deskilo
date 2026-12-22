#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #4015 -- the verdict of a branch check, from the test runner's JSON stream.
#
#   scripts/branch_check_summary.py <stream.jsonl> <exit code of the run> [path] [--reasons]
#
# Prints one verdict line and, when tests failed, their names (file first).
# With [path] (#4044: one job per named path) the line ends with it:
#
#   BRANCH CHECK: ok -- 1234 passed, 3 skipped [test/ux]
#   BRANCH CHECK: FAILED -- 1230 passed, 4 failed, 3 skipped (exit 1) [test/ux]
#   - test/features/x_test.dart: the name of the test
#
# --reasons adds what each of the first failed tests said, so that nobody has to
# search the run's log for it.
#
# A stream that is missing or has no test in it is a failure with its reason:
# a run that compiled nothing must not read as a pass.
import json
import sys


def reason_lines(error: str) -> list[str]:
    """What a failed test said: a long message keeps its start and its end, where expect() puts the reason."""
    lines = [line[:240] for line in error.splitlines() if line.strip()]
    return lines if len(lines) <= 16 else [*lines[:8], "...", *lines[-7:]]


def main() -> int:
    args = [a for a in sys.argv[1:] if a != "--reasons"]
    with_reasons = "--reasons" in sys.argv
    path, code = args[0], args[1]
    of = f" [{args[2]}]" if len(args) > 2 and args[2] else ""
    suites, tests, failed, errors = {}, {}, [], {}
    passed = skipped = 0
    try:
        with open(path, encoding="utf-8") as stream:
            for line in stream:
                line = line.strip()
                if not line.startswith("{"):
                    continue
                try:
                    event = json.loads(line)
                except ValueError:
                    continue
                kind = event.get("type")
                if kind == "suite":
                    suites[event["suite"]["id"]] = event["suite"].get("path") or "?"
                elif kind == "testStart":
                    test = event["test"]
                    tests[test["id"]] = (
                        suites.get(test.get("suiteID"), "?"),
                        test.get("name", "?"),
                    )
                elif kind == "error":
                    errors.setdefault(event["testID"], event.get("error") or "")
                elif kind == "testDone":
                    if event.get("hidden"):
                        continue
                    if event.get("skipped"):
                        skipped += 1
                    elif event.get("result") == "success":
                        passed += 1
                    else:
                        failed.append(event["testID"])
    except OSError as error:
        print(
            f"BRANCH CHECK: FAILED -- no test stream ({error.strerror}); "
            f"exit {code}{of}"
        )
        return 0
    if code == "0" and not failed and passed > 0:
        print(f"BRANCH CHECK: ok -- {passed} passed, {skipped} skipped{of}")
        return 0
    reason = "no test ran" if passed == 0 and not failed else f"{len(failed)} failed"
    print(
        f"BRANCH CHECK: FAILED -- {passed} passed, {reason}, "
        f"{skipped} skipped (exit {code}){of}"
    )
    for n, test_id in enumerate(failed[:200]):
        suite, name = tests.get(test_id, ("?", "?"))
        print(f"- {suite}: {name}")
        if with_reasons and n < 30:
            for line in reason_lines(errors.get(test_id, "")):
                print(f"    {line}")
    if len(failed) > 200:
        print(f"- ... and {len(failed) - 200} more")
    return 0


if __name__ == "__main__":
    sys.exit(main())
