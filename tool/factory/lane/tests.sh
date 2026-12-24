#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# tests.sh <test file or folder>...: runs these tests on this Mac in a few bundled entry files instead of one process per
# file (the merge run's own scripts/test_shard_run.sh, through the memory guard). Run it from the worktree.
# Why (21 Dec 2026): 59 local runs of 100 files or more took 1,037 of the 1,728 test minutes of a day and the lanes waited
# 709 minutes for the shared lock. Every file on its own compiles its test, starts a process and loads the app again.
# A file red in a bundle runs again alone, and that lone run is the verdict. Prints the counts and the failing tests only.
# A run stopped by the memory guard is tried once more in smaller bundles; its files are never started one by one.
# Exit: 0 green, 1 red, 2 wrong use, 99 stopped twice by the memory guard (no verdict).
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"   # zsh hands a list of files on as one word
set -u
[[ -f scripts/test_shard_run.sh && -f tool/test_bundles.dart ]] || { echo "tests: run it from a DesKilo worktree" >&2; exit 2; }
[[ $# -gt 0 ]] || { echo "usage: tests.sh <test file or folder>..." >&2; exit 2; }
for p in "$@"; do [[ -e "$p" && "$p" == test/* ]] || { echo "tests: no such path under test/: $p" >&2; exit 2; }; done
label=local; out=$PWD/shard
# One run at a time in a working copy: what the first deletes at its end were the lists of the second (24 Dec).
copy=/tmp/deskilo-tests-$(printf %s "$PWD" | md5 -q).lock
until mkdir "$copy" 2>/dev/null; do
  other=$(cat "$copy/pid" 2>/dev/null)
  if [[ -n "$other" ]]; then kill -0 "$other" 2>/dev/null || { rm -rf "$copy"; continue; }
  elif [[ -n $(find "$copy" -maxdepth 0 -mmin +1 2>/dev/null) ]]; then rm -rf "$copy"; continue; fi
  sleep 3
done
echo $$ > "$copy/pid"
trap 'rm -rf "$copy"' EXIT
[[ -e "$out" ]] && ! [[ -f "$out/.tests_sh" ]] && { echo "tests: $out exists and is not this tool's" >&2; exit 2; }
mkdir -p "$out"; : > "$out/.tests_sh"
trap 'rm -rf "$out" build/test_bundles "$copy"' EXIT
find "$@" -name '*_test.dart' -not -path 'test/browser/*' | sort -u > "$out/files.txt"
n=$(wc -l < "$out/files.txt" | tr -d ' ')
[[ "$n" -gt 0 ]] || { echo "tests: no test file under: $*" >&2; exit 2; }
jobs=3
start=$SECONDS
# This file opens the whole app in many cases (3.6 GB alone). Beside the others it took the run over the limit twice, so it
# runs by itself after them (22 Dec, #5434).
heavy=test/ux/nested_languages_test.dart
if [[ "$n" -gt 1 ]] && grep -qxF "$heavy" "$out/files.txt"; then
  grep -vxF "$heavy" "$out/files.txt" > "$out/files.rest"; mv "$out/files.rest" "$out/files.txt"; n=$((n - 1))
else heavy=""; fi
# About forty files to a bundle: a process keeps what its files loaded, and with a hundred files in each the run passes
# the guard's limit (22 Dec: 625 files in 6 bundles took 5.1 GB and were stopped).
per=${TEST_BUNDLES_PER_CORE:-$(( (n + jobs * 40 - 1) / (jobs * 40) ))}; [[ "$per" -ge 2 ]] || per=2
# 61 to 200 files start with two processes and about ten files to a bundle. With three, five of six runs of 101 to 200 files
# passed the guard's limit (6.2 GB) after 38 to 163 s and began again with two; those second starts took 157 to 179 s in all
# and stayed below 4.4 GB (24 hours of logs, 24 Dec).
if [[ -z "${TEST_BUNDLES_PER_CORE:-}" && "$n" -gt 60 && "$n" -le 200 ]]; then jobs=2; per=$(( (n + 19) / 20 )); fi
# A stopped run says nothing about the tests, but the shard script reads it as "red without a red file" and would start
# every file alone (30 minutes for 625 files). This stand-in refuses that second start.
export GUARD_KILLED=$out/killed
cat > "$out/tester.sh" <<'SH'
#!/usr/bin/env bash
[[ -e "$GUARD_KILLED" ]] && exit 99
"$HOME/.claude/hooks/guarded-flutter-test.sh" "$@"; code=$?
[[ $code == 99 ]] && : > "$GUARD_KILLED"
exit $code
SH
chmod +x "$out/tester.sh"
# Five files or fewer: nothing to bundle. The guard's small lane takes them beside a long run instead of behind it.
if [[ "$n" -le 5 ]]; then
  log=$(mktemp -t deskilo-tests); files=(); while IFS= read -r f; do files+=("$f"); done < "$out/files.txt"
  "$HOME/.claude/hooks/guarded-flutter-test.sh" --file-reporter "json:$out/tests.jsonl" "${files[@]}" > "$log" 2>&1; code=$?
else
for try in 1 2; do
  rm -f "$GUARD_KILLED"; log=$(mktemp -t deskilo-tests)
  GUARD_BUNDLED=1 TEST_COVERAGE=off TEST_BUNDLES=on TEST_CONCURRENCY=$jobs TEST_BUNDLES_PER_CORE=$per \
    FLUTTER_TEST="$out/tester.sh" bash scripts/test_shard_run.sh "$label" >"$log" 2>&1
  code=$?
  [[ -e "$GUARD_KILLED" ]] || break
  echo "tests: try $try stopped by the memory guard ($(sed -n 's/^GUARD: killed the test run . //p' "$log" | head -1)), $((per * jobs)) bundles; log $log"
  # The second try keeps two test processes instead of three (22 Dec: with three, smaller bundles alone were stopped again).
  per=$((per * 3)); jobs=2; export GUARD_NO_SLOT2=1
done
[[ -e "$GUARD_KILLED" ]] && { echo "tests: exit 99, no verdict: stopped twice by the memory guard"; exit 99; }
fi
grep -hE 'BUNDLE LEAK' "$log" | sort -u | head -5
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
if [[ -n "$heavy" ]]; then
  hlog=$(mktemp -t deskilo-tests)
  "$HOME/.claude/hooks/guarded-flutter-test.sh" "$heavy" > "$hlog" 2>&1; h=$?; n=$((n + 1))
  if [[ $h == 0 ]]; then echo "$heavy, run alone: green"
  elif [[ $h == 99 ]]; then echo "$heavy, run alone: no verdict, stopped by the memory guard; log $hlog"; [[ $code == 0 ]] && code=99
  else echo "FAILED $heavy, run alone; log $hlog"; grep -E "\[E\]|Expected:|Actual:" "$hlog" | sort -u | head -12 | cut -c1-220; code=1; fi
fi
waited=$(grep -aoE 'waiting for the shared test lock.* [0-9]+s$' "$log" | tail -1 | grep -oE '[0-9]+s$')
echo "tests: exit $code, $n files in $((SECONDS - start)) s${waited:+, about $waited of it waiting for the lock}; log $keep"
exit "$code"
