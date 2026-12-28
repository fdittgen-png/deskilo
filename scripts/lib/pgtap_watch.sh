#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Looks at the pgTAP files that run on copies of the database (scripts/pgtap_run.sh) and says what a slow one is doing.
# Source it after db_copies.sh: `. scripts/lib/pgtap_watch.sh`.
#
#   pgtap_watch       runs until it is ended. Once every PGTAP_LOOK seconds (60) it prints, for each file that runs
#                     longer than PGTAP_SLOW seconds (180), its query, what it waits for and who blocks it; the first
#                     time also what the planner knows of the ten largest tables. A file is stopped after PGTAP_STOP
#                     seconds (900), with the same words, and fails.
#   pgtap_slowest     the ten files that took longest, from the times that psql_on_copy.sh notes in PGTAP_TIMES.
#
# Each line begins with "#", so that a reader of the results passes over it.

# One line for each file that runs longer than $1 seconds: process|copy|the words.
pgtap_slow_files() {
  copies_sql "select a.pid || '|' || a.datname || '|' || format('%s runs for %s s; its query for %s s, %s, waits for %s; blocked by %s; query: %s',
      substr(a.application_name, 7), extract(epoch from clock_timestamp() - a.backend_start)::int,
      extract(epoch from clock_timestamp() - a.query_start)::int, a.state,
      coalesce(a.wait_event_type || ' ' || a.wait_event, 'nothing'),
      coalesce((select string_agg(format('%s (%s: %s)', b.pid, b.state, left(regexp_replace(b.query, '\s+', ' ', 'g'), 300)), ', ')
                  from pg_stat_activity b where b.pid = any (pg_blocking_pids(a.pid))), 'nobody'),
      left(regexp_replace(a.query, '\s+', ' ', 'g'), 600))
    from pg_stat_activity a
   where a.application_name like 'pgtap:%' and a.datname like '$COPIES_PREFIX%'
     and clock_timestamp() - a.backend_start > make_interval(secs => $1)
   order by a.backend_start"
}

# What the planner knows of the ten largest tables of the copy $1. A copy begins without times of its own, but with the
# row counts of the database it was made from: "planner" is the count a query is planned with, "live" the counted one.
# The size is that of the file on the disk: the size functions of Postgres wait for a lock that a test may hold.
pgtap_statistics() {
  psql "${COPIES_ADMIN%/*}/$1" -X -qtA -c "select format('#     %s: %s kB, planner %s rows, live %s, analyzed %s, by itself %s',
      s.relname, f.size / 1024, c.reltuples::bigint, s.n_live_tup, coalesce(s.last_analyze::text, 'never'), coalesce(s.last_autoanalyze::text, 'never'))
    from pg_stat_user_tables s join pg_class c on c.oid = s.relid
   cross join lateral pg_stat_file(pg_relation_filepath(c.oid), true) f
   order by f.size desc nulls last, s.relname limit 10"
}

pgtap_look() {
  local pid copy words
  while IFS='|' read -r pid copy words; do
    [ -n "$words" ] || continue
    echo "# slow: $words"
    case " $PGTAP_SEEN " in
      *" $pid "*) ;;
      *) PGTAP_SEEN="$PGTAP_SEEN $pid"; echo "#   the ten largest tables of $copy:"; pgtap_statistics "$copy" ;;
    esac
  done < <(pgtap_slow_files "${PGTAP_SLOW:-180}")
  while IFS='|' read -r pid copy words; do
    [ -n "$words" ] || continue
    echo "::error::a pgTAP file is stopped after ${PGTAP_STOP:-900} s: $words"
    pgtap_statistics "$copy"
    copies_sql "select pg_terminate_backend($pid)" > /dev/null
  done < <(pgtap_slow_files "${PGTAP_STOP:-900}")
}

pgtap_watch() {
  local nap=
  PGTAP_SEEN=
  # The watch never waits long for the database itself.
  export PGOPTIONS='-c statement_timeout=20s' PGCONNECT_TIMEOUT=10
  # The nap ends with the watch: left behind, it would keep the output open for whoever reads it.
  trap '[ -z "$nap" ] || kill "$nap" 2>/dev/null; exit 0' TERM
  while :; do
    sleep "${PGTAP_LOOK:-60}" & nap=$!
    wait "$nap"
    pgtap_look
  done
}

pgtap_slowest() {
  [ -s "$PGTAP_TIMES" ] || return 0
  echo "# the ten slowest files:"
  sort -rn "$PGTAP_TIMES" | head -10 | while read -r seconds file; do echo "#   $seconds s  $file"; done
}
