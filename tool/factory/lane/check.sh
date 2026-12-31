#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# check.sh [extra test files or folders...]: what a lint preview in CI would say about this branch, on this Mac in about five
# minutes, everything in one go. Run it from the worktree with the work committed; give the command 10 minutes.
#   1 the generated files and the code health (regen.sh)    2 no attribution line, no secret, no silent undo of the base
#   3 the analyzer over the whole project                   4 test/lint, test/i18n, the changed tests, the tests that import
#     or name a changed tool, those that still hold an English text the change took away (word_picks.py), lane_map.txt's
#     picks and the extras, bundled (tests.sh)     5 the suites of touched packages
#   6 with SQL: every changed file parses (sql_check.sh); the migrations, the snapshots and the whole pgTAP suite on this
#     Mac's own database, beside 3 and 4 (db.py; the same SQL is not run twice)
# The source rules come first (rules.py, plain Dart, two to three minutes, beside the analyzer): a red rule or a red analyzer
# ends the check there, before the long tests; the long tests leave out what the rules have shown green.
# "CHECK GREEN <sha>" is the READY evidence of an item that
# gets a merge run of its own (a migration, or WIDE): it needs no lint preview. An item that merges without a merge run
# still needs preview.sh. Not covered: build_runner output (the codegen gate of the merge run checks it).
# 3 and 4 run in CI (25 Dec): the answer is then "CHECK IN CI <sha>" with a LINT-PREVIEW run, and that run, once green, is
# the same evidence. Here they held 4.5 to 7 GB for about 14 minutes, 14 times a day, and no other session could run a test
# meanwhile. Only when GitHub is not there: CHECK_LOCAL_FILES=450 before the command runs lists up to that length here,
# as long as nobody has the long test slot or waits for it.
# The source rules run here all the same, on plain Dart and without that slot (rules.py, started by preview.sh): a red one
# is told after two to three minutes and the CI run is stopped.
# Exit: 0 green; 1 red; 2 wrong use; 4 generated files were rebuilt: commit them and run it again; 6 in CI;
# 75 no verdict: the memory guard stopped the tests or the analyzer, and nothing else is red.
# EDIT RULE: never rewrite this file in place; write a copy, check it with bash -n, and mv it over this file.
# zsh hands a list of files on as one word, so a call as "zsh check.sh" goes on in bash.
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"
set -u
T=$HOME/.claude/lane-tools
[[ -f tool/preflight.dart ]] || { echo "check: run it from a DesKilo worktree" >&2; exit 2; }
[[ -z "$(git status --porcelain -uno)" ]] || { echo "check: commit your work first (the answer belongs to one sha)" >&2; exit 2; }
int=origin/int/v3-r$(git ls-remote origin 'refs/heads/int/v3-r*' | sed 's/.*r//' | sort -n | tail -1)
git fetch -q origin "${int#origin/}" 2>/dev/null
mb=$(git merge-base HEAD "$int") || { echo "check: no merge base with $int" >&2; exit 2; }
sha=$(git rev-parse HEAD); start=$SECONDS; red=()
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
git diff --name-only --diff-filter=AMR "$mb" HEAD > "$work/changed"

# A new worktree has no resolved packages, and the analyzer then reports errors that are not there: resolve them first.
if ! python3 scripts/worktree_prepare.py > "$work/prepare" 2>&1; then
  echo "check: the packages were not resolved; doing it now"
  python3 scripts/worktree_prepare.py --resolve > "$work/prepare" 2>&1 || { tail -5 "$work/prepare"; echo "CHECK RED ${sha:0:10}: [packages cannot be resolved]"; exit 1; }
fi

# The snapshots first: the generators read what they write (contract, policies, functions).
dbsaid=""; wrote=0; suite=""
if grep -qE '^supabase/|^assets/instance/(contract|policies)|^scripts/(contract_check|function_snapshot)' "$work/changed"; then
  python3 "$T/db.py" --snapshots > "$work/db" 2>&1; x=$?
  grep '^db: WRITTEN' "$work/db" && wrote=1
  if [[ $x == 1 ]]; then red+=("database"); head -40 "$work/db"
  elif [[ $x == 0 ]]; then suite=1
  else dbsaid="; NO DATABASE VERDICT here ($(tail -1 "$work/db" | cut -c1-120)): it needs a green db-preview"; fi
fi
bash "$T/regen.sh" "$mb"; x=$?
[[ $x == 75 || $x == 99 ]] && { echo "check: no room for the generators on this Mac: no verdict, run this again"; exit 75; }
if [[ $x == 1 || ( $x == 0 && $wrote == 1 ) ]]; then
  [[ ${#red[@]} -gt 0 ]] && echo "check: and the database is red, see above"
  echo "check: commit what was written, then run this again"; exit 4
fi
[[ $x == 0 ]] || exit 1
if [[ -n "$suite" ]]; then { DB_PROCESSES=${DB_PROCESSES:-2} python3 "$T/db.py" --no-write > "$work/db" 2>&1; echo $? > "$work/dbexit"; } & suite=$!; trap 'pkill -P $suite 2>/dev/null; kill $suite 2>/dev/null; rm -rf "$work"' EXIT; fi
suite_said() { # waits for the pgTAP suite and keeps its verdict
  [[ -n "$suite" ]] || return 0
  # The exit comes from a file: this bash forgets a child that ended long ago ("not a child of this shell", 24 Dec, #4183).
  wait "$suite" 2>/dev/null; local x; x=$(cat "$work/dbexit" 2>/dev/null || echo 75); suite=""
  if [[ $x == 0 ]]; then dbsaid="; database green here"
  elif [[ $x == 1 ]]; then red+=("database"); head -80 "$work/db"
  else dbsaid="; NO DATABASE VERDICT here ($(tail -1 "$work/db" | cut -c1-120)): it needs a green db-preview"; fi
}

BASE=$mb HEAD=$sha bash scripts/tool_lines_check.sh > "$work/lines" 2>&1 || { red+=("attribution line in a commit message"); head -8 "$work/lines"; }
# The rule of the server functions' own workflow, which no merge run starts: a catch says what happened.
if grep -q '^supabase/functions/' "$work/changed" && command -v deno > /dev/null; then
  deno run -A supabase/functions/_shared/catch_check.ts > "$work/catch" 2>&1 || { red+=("a catch of a server function that says nothing"); tail -12 "$work/catch"; }
fi
if gl=$(command -v gitleaks); then
  # 22 Dec: the item's own commits only (0.1 s). The scan of the whole tree took 37 s and four cores before every check, for
  # files int has had scanned already; CI still scans the whole tree of every item.
  "$gl" git . --config .gitleaks.toml --redact=100 --no-banner --ignore-gitleaks-allow --log-opts="--text --remerge-diff $mb..$sha" > "$work/secrets" 2>&1 || { red+=("secret scan"); grep -vE '^[[:space:]]*$' "$work/secrets" | tail -12; }
fi
dart run tool/stale_base_guard.dart --head "$sha" --base "$int" --title "check" > "$work/stale" 2>&1 || { red+=("stale base: a recent change of $int is undone"); tail -12 "$work/stale"; }

if grep -qE '^supabase/(migrations|tests/database|schema)/|^assets/instance/contract' "$work/changed"; then
  bash "$T/sql_check.sh" "$int" > "$work/sql" 2>&1 && ! grep -q 'NOT READY YET' "$work/sql" || { red+=("sql"); tail -12 "$work/sql"; }
fi

# The two-session scripts need a server, so they run in CI only. One that calls a changed function is named in the verdict
# (22 Dec, #5439: a refusal got another code, the script still expected the old one, and the merge run was red).
races=$(sed -nE 's#^supabase/schema/functions/(.*)\.sql$#\1#p' "$work/changed" | while read -r f; do grep -lw -- "$f" scripts/*race*.sh; done | sort -u | sed 's#.*/##' | tr '\n' ' ')
racesaid=""
[[ -n "$races" ]] && racesaid="; RACES NOT RUN HERE, before READY: gh workflow run db-preview.yml --ref <pushed lane branch> -f race=\"${races% }\""

# The journeys of the browser walk need a built app and a database, so they run in CI only. One that taps or reads a word this
# change takes away or moves is named in the verdict (24 Dec: one item stopped four, seen hours after its merge).
walks=$(python3 "$T/walk_picks.py" "$mb" "$sha" 2>/dev/null | cut -f1 | tr '\n' ' '); walks=${walks% }
walksaid=""   # preview.sh, which a run in CI goes through, starts them itself
[[ -n "$walks" ]] && walksaid="; JOURNEYS NOT WALKED HERE, before READY: gh workflow run browser-walk.yml --ref <pushed lane branch> -f journeys=\"$walks\" (not between 23:00 and 01:00 in Paris)"

for pk in $(sed -nE 's#^packages/([^/]+)/.*#\1#p' "$work/changed" | sort -u); do
  [[ -d "packages/$pk/test" ]] || continue
  # a package that needs Flutter says so itself
  if grep -q 'sdk: flutter' "packages/$pk/pubspec.yaml"; then runner="$HOME/.claude/hooks/guarded-flutter-test.sh"; else runner="dart test"; fi
  (cd "packages/$pk" && dart pub get && dart analyze --fatal-infos && $runner) > "$work/pk" 2>&1 || { red+=("package $pk"); tail -20 "$work/pk"; }
done

# The long test slot of this Mac is taken, or somebody waits for it already.
busy() {
  local t
  [[ -d /tmp/deskilo-guarded-test.lock ]] && kill -0 "$(cat /tmp/deskilo-guarded-test.lock/pid 2>/dev/null)" 2>/dev/null && return 0
  for t in /tmp/deskilo-guard-queue/*; do [[ -e "$t" ]] && kill -0 "${t##*-}" 2>/dev/null && return 0; done
  return 1
}
picks=$( { python3 "$T/lane_map_picks.py" "$T/first_tests.txt" "$work/changed"
           grep -E '^test/.*_test\.dart$' "$work/changed" | grep -vE '^test/(lint|i18n|browser|topology)/'
           python3 "$T/tool_picks.py" "$work/changed"
           python3 "$T/word_picks.py" "$work/changed" "$mb"
           python3 "$T/lane_map_picks.py" "$T/lane_map.txt" "$work/changed"
           printf '%s\n' "$@"; } | awk 'NF' | sort -u | while read -r p; do [[ -e "$p" ]] && echo "$p"; done)
# A migration handed in behind others not on int yet leaves a gap in the numbers, which this one test counts as an error.
grep -q '^supabase/migrations/' "$work/changed" && picks=$(grep -v '^test/tool/project_scale_test.dart$' <<< "$picks")
# shellcheck disable=SC2086 # one word per path
files=$(find test/lint test/i18n $picks -name '*_test.dart' | sort -u | wc -l | tr -d ' ')
if [[ "$files" -gt ${CHECK_LOCAL_FILES:-0} ]] || busy; then
  if [[ ${#red[@]} -gt 0 ]]; then
    printf 'CHECK RED %s:' "${sha:0:10}"; printf ' [%s]' "${red[@]}"; echo '; the analyzer and the tests have not run'; exit 1
  fi
  echo "check: $files test files: the analyzer and the tests run in CI"
  PREVIEW_NOREGEN=1 PREVIEW_FORCE=1 bash "$T/preview.sh" "$int" || { echo "CHECK RED ${sha:0:10}: [what preview.sh names above]"; exit 1; }
  suite_said
  [[ ${#red[@]} -gt 0 ]] && { echo "CHECK RED ${sha:0:10}: [database]; the LINT-PREVIEW above says the rest"; exit 1; }
  echo "CHECK IN CI ${sha:0:10}: everything checked here is green$dbsaid$racesaid; the LINT-PREVIEW above, once green, is the rest of the READY evidence"; exit 6
fi
# 24 Dec: since Monday 12 of 15 red checks were red by a source rule, told after 11 minutes. The analyzer and the long tests
# never fit into the memory together anyway, the analyzer and the rules do: these two first, and nothing long when one is red.
( bash "$T/analyze.sh" > "$work/analyze" 2>&1; echo $? > "$work/analyze.exit" ) &
RULES_CHANGED=$work/changed python3 "$T/rules.py" > "$work/rules" 2>&1; ruled=$?
grep '^rules:' "$work/rules" | tail -2
wait $!
if [[ $ruled == 1 ]]; then red+=("source rules"); grep -v '^rules:' "$work/rules"; fi
x=$(cat "$work/analyze.exit" 2>/dev/null)
if [[ $ruled == 1 || ( "$x" != 0 && "$x" != 99 && "$x" != 75 ) ]]; then
  [[ "$x" == 0 || "$x" == 99 || "$x" == 75 ]] || { red+=("analyze"); tail -20 "$work/analyze"; }
  suite_said
  printf 'CHECK RED %s after %s s:' "${sha:0:10}" "$((SECONDS - start))"; printf ' [%s]' "${red[@]}"; echo '; the long tests have not run'; exit 1
fi
# What the rules have shown green does not run a second time; without their verdict everything runs, as before.
whole="test/lint test/i18n"
if [[ $ruled == 0 ]]; then
  whole=$(RULES_CHANGED=$work/changed python3 "$T/rules.py" --left | sed -nE 's/^  left to CI: ([^ ]+) .*/\1/p' | while read -r p; do [[ -e "$p" ]] && echo "$p"; done)
  picks=$(for p in $picks; do case "$p" in (test/lint/*|test/i18n/*|test/lint|test/i18n) ;; (*) echo "$p" ;; esac; done)
fi
# shellcheck disable=SC2086 # one word per path
bash "$T/tests.sh" $whole $picks > "$work/tests" 2>&1; x=$?
# 99 and 75: the memory guard stopped it or had no room. That says nothing about the work.
none=()
if [[ $x == 99 || $x == 75 ]]; then none+=("tests"); elif [[ $x != 0 ]]; then red+=("tests"); fi
tail -60 "$work/tests"
wait
x=$(cat "$work/analyze.exit" 2>/dev/null)
if [[ "$x" == 99 || "$x" == 75 ]]; then none+=("analyze"); tail -5 "$work/analyze"
elif [[ "$x" != 0 ]]; then red+=("analyze"); tail -20 "$work/analyze"; fi

suite_said
took="$((SECONDS - start)) s"
if [[ ${#red[@]} -gt 0 ]]; then
  printf 'CHECK RED %s after %s:' "${sha:0:10}" "$took"; printf ' [%s]' "${red[@]}"; echo; exit 1
fi
if [[ ${#none[@]} -gt 0 ]]; then
  printf 'CHECK NO VERDICT %s after %s:' "${sha:0:10}" "$took"; printf ' [%s]' "${none[@]}"
  echo " stopped for lack of memory, nothing is red$dbsaid$racesaid$walksaid. In CI instead: CHECK_LOCAL_FILES=1 before the same command"; exit 75
fi
echo "CHECK GREEN ${sha:0:10} in $took (base $int)$dbsaid$racesaid$walksaid"
