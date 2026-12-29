#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Copies of the replayed database, for test files and scripts that run side by side: in one database they would wait
# on each other's locks and sequences, or meet each other's rows. Source it: `. scripts/lib/db_copies.sh`.
#
#   copies_make URL N   makes N copies, each with the owner and the settings of the database itself. Postgres copies
#                       only a database nobody is connected to, so this one is closed for a few seconds; the services
#                       of the stack reconnect by themselves.
#   copies_take         takes a copy that no other process holds, waiting for one, and names it in COPY_URL. It is
#                       free again when the calling process ends.
#   copies_take_two     takes two of them, the second in COPY_URL_2. One caller at a time holds a copy while it waits
#                       for another, and whoever holds all it needs ends without waiting, so nobody waits for ever.
#                       It needs copies_make with N of two or more.
#   copies_drop         removes them.
#
# It signs in as the superuser of the disposable stack on this machine and refuses any other address.

COPIES_PREFIX=test_copy_

# SQL as the superuser, from a database that is not being copied.
copies_sql() { psql "$COPIES_ADMIN" -X -qtA -v ON_ERROR_STOP=1 -c "$1"; }

copies_make() {
  local db=${1##*/} owner k
  case "$1" in
    *@127.0.0.1:* | *@localhost:*) ;;
    *) echo "::error::only the database of a local stack is copied" >&2; return 1 ;;
  esac
  export COPIES_URL=$1 COPIES=$2 COPIES_LOCKS
  COPIES_ADMIN=${1/:\/\/postgres:/:\/\/supabase_admin:}; COPIES_ADMIN=${COPIES_ADMIN%/*}/template1
  COPIES_LOCKS=$(mktemp -d) || return 1
  copies_drop || return 1
  owner=$(copies_sql "select quote_ident(pg_get_userbyid(datdba)) from pg_database where datname = '$db'") || return 1
  copies_sql "alter database \"$db\" with allow_connections false" || return 1
  for ((k = 1; k <= COPIES; k++)); do
    # Before each copy, not only the first: a session that was signing in at the moment of the closing is still let in.
    copies_sql "select count(pg_terminate_backend(pid)) from pg_stat_activity where datname = '$db'" > /dev/null
    copies_sql "create database $COPIES_PREFIX$k template \"$db\" strategy file_copy owner $owner" || break
    # The settings of a database and of a role in it stay behind when it is copied.
    copies_sql "insert into pg_db_role_setting select c.oid, s.setrole, s.setconfig
         from pg_db_role_setting s join pg_database d on d.oid = s.setdatabase, pg_database c
        where d.datname = '$db' and c.datname = '$COPIES_PREFIX$k'" || break
  done
  copies_sql "alter database \"$db\" with allow_connections true" && [ "$k" -gt "$COPIES" ]
}

# The number of a free copy in K, held by the open file 9.
copies_free() {
  while :; do
    for ((K = 1; K <= COPIES; K++)); do
      # The lock belongs to the open file, so it ends with the last process that has it open.
      exec 9> "$COPIES_LOCKS/$K"
      if flock -n 9; then return; fi
    done
    sleep .05
  done
}

# shellcheck disable=SC2034 # COPY_URL is read by the script that sources this file
copies_take() { copies_free; COPY_URL=${COPIES_URL%/*}/$COPIES_PREFIX$K; }

# shellcheck disable=SC2034 # COPY_URL and COPY_URL_2 are read by the script that sources this file
copies_take_two() {
  exec 7> "$COPIES_LOCKS/two"
  until flock -n 7; do sleep .05; done
  copies_take
  exec 8>&9  # the first copy stays held here while 9 looks for the second
  copies_free; COPY_URL_2=${COPIES_URL%/*}/$COPIES_PREFIX$K
  exec 7>&-
}

copies_drop() {
  local k
  for ((k = 1; k <= ${COPIES:-0}; k++)); do
    copies_sql "drop database if exists $COPIES_PREFIX$k with (force)" || return 1
  done
}
