#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #3731 (K4) — the released apps still work on the schema after all migrations.
#
#   bash scripts/consumer_contract_check.sh "$DB_URL"
#
# For every contracts/consumer/releases/*.json (each extracted from its release tag by
# tool/consumer_contract.dart), every function the release calls must still exist and accept the parameters it
# sends, and every table and column it reads or writes must still be there. A failure names the object and the last
# migration that defines it.
#
# Then the names of the answers: each name a released app reads an answer by must still be one its function can give.
# This is a hint of coverage and no proof (what it cannot see: the header of consumer_contract_answers.sql). A
# difference that is meant has its line with a reason in contracts/consumer/answers_meant.json. A contract without
# "answers" is named as "answers not known": a green check says nothing about the answers of that release.
# A line with "difference" is about a kind of value, which this check does not look at: those of the answers that must
# not go wrong are held by supabase/tests/database/*_answers_*.sql and test/lint/consumer_answer_kinds_test.dart. The
# output says for each release how many functions that is, and names those whose kinds are not known.
#
#   bash scripts/consumer_contract_check.sh "$DB_URL" --not-given CONTRACT.json
#
# prints instead, for a new contract, the names its own server does not give ("function<TAB>path"). DB_URL is then a
# database with the migrations of that tag, and tool/consumer_contract.dart --not-given takes the lines in.
#
# It first proves it can fail: planted contracts (a parameter and a table that do not exist; an answer whose name was
# renamed, or is left only in a comment) must be reported and a value that was only added must not, or the check itself
# is broken and the step fails.
set -euo pipefail
DB_URL="${1:?usage: consumer_contract_check.sh DB_URL}"
here="$(cd "$(dirname "$0")/.." && pwd)"
body="$here/scripts/consumer_contract_check.sql"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

check() { # $1 = contract JSON file; prints one failure per line
  { printf 'with c as (select $cc$'; cat "$1"; printf '$cc$::jsonb as j),\n'; grep -v '^--' "$body"; } > "$tmp/q.sql"
  psql "$DB_URL" -v ON_ERROR_STOP=1 -At -F $'\t' -f "$tmp/q.sql"
}

# The names of the answers of all contracts in one go: the texts of the functions are taken apart once.
# The planted answers go through with them, so that the proof costs no second reading.
# $1 = the file of the meant differences, the rest = contract JSON files; prints the rows of consumer_contract_answers.sql, by tabs.
check_answers() {
  local meant="$1" f
  shift
  set -- "$tmp/planted_answers.json" "$@"
  {
    echo 'create temp table cc_release (name text, contract jsonb);'
    echo 'create temp table cc_meant (line jsonb);'
    cat "$tmp/planted.sql"
    for f in "$tmp/planted_meant.json" "$meant"; do
      printf 'insert into cc_meant select l from jsonb_array_elements($cc$'; cat "$f"; printf '$cc$::jsonb) l where not l ? '\''difference'\'';\n'
    done
    for f in "$@"; do
      printf "insert into cc_release values ('%s', " "$(basename "$f" .json)"
      printf '$cc$'; cat "$f"; printf '$cc$::jsonb);\n'
    done
    cat "$here/scripts/consumer_contract_answers.sql"
  } > "$tmp/a.sql"
  psql "$DB_URL" -q -v ON_ERROR_STOP=1 -At -F $'\t' -f "$tmp/a.sql"
}

last_definer() { # $1 = object name: the last migration that creates it
  grep -lE "(function|table|view)[[:space:]]+(if not exists[[:space:]]+)?public\.$1\b" "$here"/supabase/migrations/*.sql 2>/dev/null \
    | sort | tail -1 | xargs -r basename
}

# Copies of invoice_email_state_v1 that exist only as a text, each read by the name "available".
cat > "$tmp/planted.sql" <<'EOF'
create temp table cc_planted (name, of, was, becomes, tail) as values
  ('planted_renamed', 'invoice_email_state_v1', 'available', 'available_now', ''),
  ('planted_comment', 'invoice_email_state_v1', 'available', 'available_now', E'\n-- ''available''\n/* ''available'' */'),
  ('planted_meant', 'invoice_email_state_v1', 'available', 'available_now', ''),
  ('planted_added', 'invoice_email_state_v1', '', '', E'\nselect jsonb_build_object(''available'', true, ''added_since'', 1)');
EOF
cat > "$tmp/planted_answers.json" <<'EOF'
{"answers": {"planted_renamed": {"Reader a.dart": ["available"]},
             "planted_comment": {"Reader a.dart": ["available"]},
             "planted_meant": {"Reader a.dart": ["available"]},
             "planted_added": {"Reader a.dart": ["available", "sends[].available"]}}}
EOF
cat > "$tmp/planted_meant.json" <<'EOF'
[{"release": "planted_answers", "function": "planted_meant", "path": "available", "reason": "planted"},
 {"release": "planted_answers", "function": "planted_added", "path": "available", "reason": "not needed"},
 {"release": "planted_answers", "function": "planted_added", "path": "sends[].available", "difference": "kind", "reason": "not about a name"}]
EOF
if [ "${2:-}" = --not-given ]; then
  echo '[]' > "$tmp/none.json"
  check_answers "$tmp/none.json" "${3:?--not-given needs a contract}" | awk -F '\t' '$1 !~ /^planted/ && $4 != "" { print $2 "\t" $3 }' | LC_ALL=C sort -u
  exit 0
fi

cat > "$tmp/planted.json" <<'EOF'
{"functions": {"deskilo_schema_version": [["p_consumer_contract_planted"]]}, "optional": [],
 "tables": {"consumer_contract_planted_table": null}}
EOF
planted="$(check "$tmp/planted.json" | wc -l | tr -d ' ')"
if [ "$planted" != 2 ]; then
  echo "::error::consumer contract self-test: a planted parameter and table gave $planted findings, not 2 — the check is broken"
  exit 1
fi

shopt -s nullglob
files=("$here"/contracts/consumer/releases/*.json)
if [ ${#files[@]} -eq 0 ]; then
  echo "::error::no release contract in contracts/consumer/releases"
  exit 1
fi
rc=0
for f in "${files[@]}"; do
  rel="$(basename "$f" .json)"
  out="$(check "$f")"
  if [ -z "$out" ]; then
    echo "consumer contract $rel: every call and column it uses is still served"
    continue
  fi
  rc=1
  while IFS=$'\t' read -r msg obj; do
    echo "::error::release $rel — $msg (last defined in $(last_definer "$obj"))"
  done <<< "$out"
done

all="$(check_answers "$here/contracts/consumer/answers_meant.json" "${files[@]}")"
planted="$(awk -F '\t' '$1 ~ /^planted/ && $2 != ""' <<< "$all" | cut -f 2,3,4 | tr '\t\n' ' ;' || true)"
expected='planted_added available ;planted_comment available Reader a.dart;planted_renamed available Reader a.dart;'
if [ "$planted" != "$expected" ]; then
  echo "::error::consumer contract self-test: the planted answers gave \"$planted\", not \"$expected\" — the check is broken"
  exit 1
fi
out="$(grep -v '^planted_answers' <<< "$all" || true)"
answers_rc=0
while IFS='|' read -r rel fn path reader; do
  if [ -z "$fn" ]; then
    echo "consumer contract $rel: $path"
    continue
  fi
  answers_rc=1
  if [ -z "$reader" ]; then
    echo "::error::contracts/consumer/answers_meant.json — $rel, $fn, $path: the name is there, take the line out"
  else
    echo "::error::release $rel — function $fn: nothing it answers with has the name of $path any more, read by $reader (last defined in $(last_definer "$fn"))"
  fi
done <<< "$(tr '\t' '|' <<< "$out")"  # an empty field would be lost between tabs, which count as blanks
[ "$answers_rc" -ne 0 ] || echo "consumer contract: every name judged above is still in the text of its function"
exit $((rc | answers_rc))
