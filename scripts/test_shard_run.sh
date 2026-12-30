#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# One quality shard's tests: scripts/test_shard_run.sh <shard>
#
# Reads shard/files.txt (tool/quality_shard.dart select) and leaves what the
# envelope step reads: shard/tests.jsonl (one suite per test file),
# shard/tests-exit.txt (the verdict) and, with coverage, shard/lcov.info.
#
#   TEST_COVERAGE=on|off   `--coverage` or not (off on train and check runs)
#   TEST_BUNDLES=on|off    bundled entrypoints or every file alone (off on the
#                          nightly and on a dispatch with bundle=off)
#   TEST_CONCURRENCY=n     test processes at once (default one per core). A
#                          runner has 16 GB, and a bundle with the demo
#                          journeys peaks near 3 GB between two collections
#   FLUTTER_TEST           the test command (default `flutter test`; on a
#                          workstation, the guarded wrapper)
#   TEST_LIMIT_MIN=n       ends a run of the tests after n minutes and names what was still running. Shorter than the
#                          limit of the job: a job that is cancelled leaves no log, so a test that never ends stays unnamed
#   TESTS_DAY              the day the tests believe in (scripts/tests_day.sh);
#                          empty is today
#
# Bundled: the files that may share an isolate run in a few compiled
# entrypoints (tool/test_bundles.dart), which saves a compile and a process
# start per file. When the bundled run is red, every red bundled file runs
# AGAIN ALONE in this job, and the verdict is that lone run: a file red only
# when bundled is a BUNDLE LEAK, a warning to fix in the tests, never a failure
# of the change. A stream that cannot be read reruns the whole shard alone.
set -uo pipefail

shard=${1:?usage: test_shard_run.sh <shard>}
mkdir -p shard
rm -f shard/tests.jsonl shard/lcov.info shard/tests-exit.txt
cov=()
[ "${TEST_COVERAGE:-on}" = "off" ] || cov=(--coverage)
jobs=${TEST_CONCURRENCY:-$(nproc 2>/dev/null || sysctl -n hw.ncpu)}
if [ -n "${TESTS_DAY:-}" ]; then FLUTTER_TEST='bash scripts/tests_day.sh app flutter test'; fi
read -r -a tester <<< "${FLUTTER_TEST:-flutter test}"

# A runner that runs out of memory dies with "The runner has received a
# shutdown signal" and names no test. The lowest free memory seen so far is
# printed whenever it falls below 4 GB, so the log says it before the end.
#
# Under 2 GB it also names what holds the memory: the bundle that was loaded
# last (a load starts with its compile) and the five largest processes, each
# with its size and the files it was started with.
largest_processes() {
  local loaded
  loaded=$(cat shard/*.jsonl 2>/dev/null | grep -o '"name":"loading [^"]*' | tail -1)
  echo "memory:   loaded last: ${loaded##*/}"
  ps -eo rss=,args= | sort -rn | head -5 | awk '{
    names = ""
    for (i = 2; i <= NF; i++) {
      if ($i ~ /^-/) continue
      n = split($i, part, "/")
      names = names " " part[n]
    }
    printf "memory:   %d MB%s\n", $1 / 1024, substr(names, 1, 160)
  }'
}
if [ -r /proc/meminfo ]; then
  (
    low=4096
    while sleep 5; do
      free=$(awk '/^MemAvailable/ { print int($2 / 1024) }' /proc/meminfo)
      if [ "$free" -lt "$low" ]; then
        low=$free
        echo "memory: $free MB free, the lowest of this shard so far"
        [ "$free" -ge 2048 ] || largest_processes
      fi
    done
  ) &
  watch=$!
  trap 'kill "$watch" 2>/dev/null' EXIT
fi

# Names the tests of stream $1 that had begun and not ended, and the files still being loaded.
still_running() {
  python3 - "$1" <<'PY'
import json, sys
suites, begun = {}, {}
for line in open(sys.argv[1], errors="replace"):
    try:
        e = json.loads(line)
    except ValueError:
        continue
    if not isinstance(e, dict):
        continue
    if e.get("type") == "suite":
        suites[e["suite"]["id"]] = e["suite"].get("path")
    elif e.get("type") == "testStart":
        begun[e["test"]["id"]] = e["test"]
    elif e.get("type") == "testDone":
        begun.pop(e.get("testID"), None)
for t in begun.values():
    print(f"::error::never ended: {t['name']} ({suites.get(t.get('suiteID'))})")
PY
}

# flutter test over the files in list $1, stream to $2; prints the exit code.
# Nothing after it runs when the time limit ended it: what stood still once would stand still again.
run_tests() {
  local list=$1 stream=$2 files=() line
  while IFS= read -r line; do [ -n "$line" ] && files+=("$line"); done < "$list"
  rm -rf coverage
  local limit=() code
  if [ -n "${TEST_LIMIT_MIN:-}" ] && command -v timeout > /dev/null; then limit=(timeout -k 30 "${TEST_LIMIT_MIN}m"); fi
  ${limit[@]+"${limit[@]}"} "${tester[@]}" ${cov[@]+"${cov[@]}"} --concurrency "$jobs" --file-reporter "json:$stream" "${files[@]}" >&2
  code=$?
  if [ ${#limit[@]} -gt 0 ] && { [ $code -eq 124 ] || [ $code -eq 137 ]; }; then
    echo "::error::the tests did not end within $TEST_LIMIT_MIN minutes" >&2
    still_running "$stream" >&2
    code=124
  fi
  echo $code
}

finish() {
  echo "$1" > shard/tests-exit.txt
  echo "shard $shard: exit $1"
  exit "$1"
}

keep_lcov() { [ ${#cov[@]} -eq 0 ] || cp coverage/lcov.info "$1" 2>/dev/null || true; }

if [ "${TEST_BUNDLES:-on}" = "off" ]; then
  echo "shard $shard: every file alone"
  code=$(run_tests shard/files.txt shard/tests.jsonl)
  keep_lcov shard/lcov.info
  finish "$code"
fi

rm -rf build/test_bundles
dart run tool/test_bundles.dart generate --files shard/files.txt --shard "$shard" \
  --bundles "$(( jobs * ${TEST_BUNDLES_PER_CORE:-2} ))" --dir build/test_bundles \
  --processes "$jobs" --manifest shard/bundles.json --args shard/bundled-args.txt \
  || { echo "::error::the bundle generator failed"; finish 1; }

code=$(run_tests shard/bundled-args.txt shard/bundled.jsonl)
[ "$code" != 124 ] || finish 124
keep_lcov shard/bundled-lcov.info
if ! dart run tool/test_bundles.dart unbundle --manifest shard/bundles.json \
    --stream shard/bundled.jsonl --exit-code "$code" \
    --out shard/tests.jsonl --rerun shard/rerun.txt; then
  echo "the unbundler failed: the whole shard runs again alone"
  rm -f shard/tests.jsonl
  cp shard/files.txt shard/rerun.txt
fi

if [ ! -s shard/rerun.txt ]; then
  # Nothing to rerun: green, or red only in files that already ran alone.
  cp shard/bundled-lcov.info shard/lcov.info 2>/dev/null || true
  finish "$code"
fi

echo "::group::$(wc -l < shard/rerun.txt) files again, alone"
rcode=$(run_tests shard/rerun.txt shard/rerun.jsonl)
echo "::endgroup::"
bundled=(--manifest shard/bundles.json)
[ -f shard/tests.jsonl ] && bundled+=(--bundled shard/tests.jsonl)
dart run tool/test_bundles.dart merge "${bundled[@]}" \
  --rerun-stream shard/rerun.jsonl --rerun shard/rerun.txt --out shard/merged.jsonl
kept=$?
mv shard/merged.jsonl shard/tests.jsonl
if [ ${#cov[@]} -gt 0 ]; then
  dart run tool/test_bundles.dart lcov --in shard/bundled-lcov.info \
    --in coverage/lcov.info --out shard/lcov.info || rm -f shard/lcov.info
fi
# The verdict is the lone run's, and red when a file that ran alone the first
# time was red.
[ "$rcode" -ne 0 ] && finish "$rcode"
[ "$kept" -ne 0 ] && finish 1
finish 0
