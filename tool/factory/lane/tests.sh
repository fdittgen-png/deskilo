#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# tests.sh <test file or folder>...: runs these tests on this Mac in a few bundled entry files instead of one process per
# file (the merge run's own scripts/test_shard_run.sh, through the memory guard). Run it from the worktree.
# Why (21 Dec 2026): 59 local runs of 100 files or more took 1,037 of the 1,728 test minutes of a day and the lanes waited
# 709 minutes for the shared lock. Every file on its own compiles its test, starts a process and loads the app again.
# A file red in a bundle runs again alone, and that lone run is the verdict. Prints the counts and the failing tests only.
# Exit: 0 green, 1 red, 2 wrong use, 99 stopped by the memory guard.
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
set -u
[[ -f scripts/test_shard_run.sh && -f tool/test_bundles.dart ]] || { echo "tests: run it from a DesKilo worktree" >&2; exit 2; }
[[ $# -gt 0 ]] || { echo "usage: tests.sh <test file or folder>..." >&2; exit 2; }
for p in "$@"; do [[ -e "$p" && "$p" == test/* ]] || { echo "tests: no such path under test/: $p" >&2; exit 2; }; done
label=local; out=$PWD/shard
[[ -e "$out" ]] && ! [[ -f "$out/.tests_sh" ]] && { echo "tests: $out exists and is not this tool's" >&2; exit 2; }
mkdir -p "$out"; : > "$out/.tests_sh"
trap 'rm -rf "$out" build/test_bundles' EXIT
find "$@" -name '*_test.dart' -not -path 'test/browser/*' | sort -u > "$out/files.txt"
n=$(wc -l < "$out/files.txt" | tr -d ' ')
[[ "$n" -gt 0 ]] || { echo "tests: no test file under: $*" >&2; exit 2; }
jobs=3
log=$(mktemp -t deskilo-tests)
start=$SECONDS
GUARD_BUNDLED=1 TEST_COVERAGE=off TEST_BUNDLES=on TEST_CONCURRENCY=$jobs TEST_BUNDLES_PER_CORE=${TEST_BUNDLES_PER_CORE:-2} \
  FLUTTER_TEST="$HOME/.claude/hooks/guarded-flutter-test.sh" bash scripts/test_shard_run.sh "$label" >"$log" 2>&1
code=$?
grep -hE 'BUNDLE LEAK|^GUARD: killed' "$log" | sort -u | head -5
python3 -I - "$out/tests.jsonl" <<'PY'
import json, sys
suites, tests, bad, passed, skipped, errors = {}, {}, [], 0, 0, {}
try:
    lines = open(sys.argv[1], errors='replace')
except OSError:
    print('tests: no result stream; see the log'); sys.exit()
for line in lines:
    try: e = json.loads(line)
    except ValueError: continue
    if not isinstance(e, dict): continue
    kind = e.get('type')
    if kind == 'suite': suites[e['suite']['id']] = e['suite']['path']
    elif kind == 'testStart': tests[e['test']['id']] = (e['test']['name'], e['test']['suiteID'])
    elif kind == 'error': errors.setdefault(e['testID'], []).append(e.get('error', ''))
    elif kind == 'testDone' and not e.get('hidden'):
        if e.get('skipped'): skipped += 1
        elif e.get('result') == 'success': passed += 1
        else: bad.append(e['testID'])
print(f'{passed} passed, {skipped} skipped, {len(bad)} failed')
for i in bad[:40]:
    name, suite = tests.get(i, ('?', None))
    print(f'FAILED {suites.get(suite, "?")}: {name}')
    for text in errors.get(i, [])[:1]:
        # expect() puts its reason last: a long message keeps its start and its end
        said = [l for l in text.splitlines() if l.strip()]
        for l in said if len(said) <= 16 else said[:8] + ['...'] + said[-7:]: print('    ' + l[:220])
PY
keep=$log
waited=$(grep -aoE 'waiting for the shared test lock.* [0-9]+s$' "$log" | tail -1 | grep -oE '[0-9]+s$')
echo "tests: exit $code, $n files in $((SECONDS - start)) s${waited:+, about $waited of it waiting for the lock}; log $keep"
exit $code
