#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""The backup of a whole installation by hand: writes its rows to a folder, and brings such a folder into a new installation.

  BACKUP_DATABASE_URL=... python3 -B scripts/backup.py out FOLDER
  BACKUP_DATABASE_URL=... python3 -B scripts/backup.py in FOLDER

The address of the database is read from the environment only and never said. For a database in a container beside it:
  --psql 'docker exec -i NAME psql -U postgres -d DATABASE'       pg_dump is called in the same way

out writes a new folder for its owner only: the rows of every business, the accounts and how they sign in, the version, and how many rows
each table has. It changes nothing in the database. It reads in one snapshot, counts each table there and again in the file, and keeps no
folder when a table differs or when the run breaks off. Which tables stay behind is decided in scripts/recovery/authority.py.

in writes only into an installation without a business and without an account, made by the migrations of the same version. It writes in
one transaction, or nothing, and keeps it only when every table has the rows of the backup. No trigger runs meanwhile. What belongs to
the new installation itself stays: its identity, who answers for it, the list of its decisions, the address of its functions.

Not in it: the files, the functions, the secrets of the Vault, sessions and second factors. docs/guides/OPERATIONS.md says how each
comes back.

pg_dump must not be older than the database. When the one of this machine is, or when there is none, docker runs it from the image the
Supabase CLI uses.

Exit 0: the backup is whole, or it is in. 1: no, and the lines say why. 2: it could not do it, so nothing is proven.
"""
import argparse
import itertools
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

sys.path.append(str(Path(__file__).resolve().parent / 'recovery'))

from authority import ACCOUNTS, counters_that_stay, dump_selection, travels  # noqa: E402
from lib.backup_file import FORMAT, MANIFEST, ROWS, Rows, opened, statement  # noqa: E402
from lib.business_copy import READ_ONLY, CannotLook, Database, Refused, exit_of, literal, new_folder, quoted, stop_cleanly  # noqa: E402
from lib.business_move_in import WRITE, switch_triggers_off  # noqa: E402

ADDRESS = 'BACKUP_DATABASE_URL'
# The database image of the Supabase CLI this repository uses. Its major version is that of supabase/config.toml.
IMAGE = os.environ.get('SUPABASE_INTERNAL_IMAGE_REGISTRY', 'public.ecr.aws') + '/supabase/postgres:17.6.1.171'
FACTS = """select jsonb_build_object(
  'postgres', current_setting('server_version_num')::int / 10000,
  'at', now(),
  'schema', (select max(version) from public.deskilo_schema_version),
  'businesses', (select count(*) from public.workspaces),
  'accounts', (select count(*) from auth.users),
  'tables', (select jsonb_agg(relname order by relname) from pg_catalog.pg_class where relnamespace = 'public'::regnamespace and relkind = 'r'),
  'counters', (select coalesce(jsonb_object_agg(s.relname, t.relname), '{}') from pg_catalog.pg_class s
    left join pg_catalog.pg_depend d on d.classid = 'pg_catalog.pg_class'::regclass and d.objid = s.oid and d.deptype in ('a', 'i')
      and d.refclassid = 'pg_catalog.pg_class'::regclass
    left join pg_catalog.pg_class t on t.oid = d.refobjid where s.relnamespace = 'public'::regnamespace and s.relkind = 'S'),
  'files', (select coalesce(jsonb_object_agg(b.id, (select count(*) from storage.objects o where o.bucket_id = b.id)), '{}') from storage.buckets b),
  'rules', (select coalesce(jsonb_agg(r order by r), '[]') from (
    select 'the trigger ' || tgname || ' on auth.users' from pg_catalog.pg_trigger where tgrelid = 'auth.users'::regclass and not tgisinternal
    union all select 'the policy ' || policyname || ' on storage.objects' from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects'
    union all select 'the bucket ' || id from storage.buckets) x(r)))::text;"""


def facts(talk):
    """What has to be known of an installation before one of its rows is read or written."""
    if talk.ask("select to_regclass('public.deskilo_schema_version') is not null;") != ['t']:
        raise Refused('there is no DesKilo in this database: make the installation first')
    return json.loads(talk.ask(FACTS)[0])


def travelling(known):
    """The tables of a backup, with their schema: those of DesKilo that travel, and the accounts."""
    return [f'public.{name}' for name in known['tables'] if travels(name)] + ACCOUNTS


def counted(talk, tables):
    """How many rows each of the [tables] has now."""
    each = ' union all '.join(f"select {literal(t)} as t, (select count(*) from {'.'.join(map(quoted, t.split('.')))}) as n" for t in tables)
    return json.loads(talk.ask(f'select jsonb_object_agg(t, n)::text from ({each}) x;')[0])


def its_own(talk, known):
    """A print of the rows that belong to the installation itself, per table."""
    each = ' union all '.join(f"select {literal(t)} as t, (select md5(coalesce(string_agg(r::text, ',' order by r::text), '')) from public.{quoted(t)} r) as n"
                              for t in known['tables'] if not travels(t))
    return json.loads(talk.ask(f'select jsonb_object_agg(t, n)::text from ({each}) x;')[0])


def major_of(command):
    """The major version of the program, or 0 when it is not there."""
    try:
        said = subprocess.run([*command, '--version'], capture_output=True, text=True, timeout=60, check=False).stdout
        return int(said.split(') ')[1].split('.')[0])
    except (OSError, ValueError, IndexError, subprocess.TimeoutExpired):
        return 0


def pg_dump(db, major):
    """The command that runs a pg_dump of the version [major] or newer against the database."""
    if db.psql != ['psql']:
        return [word[:-4] + 'pg_dump' if Path(word).name == 'psql' else word for word in db.psql]
    if major_of(['pg_dump']) >= major:
        return ['pg_dump']
    if not shutil.which('docker'):
        raise CannotLook(f'the database is Postgres {major}, and this machine has no pg_dump that new and no docker: install one of the two')
    of_image = int(IMAGE.split(':')[-1].split('.')[0])
    if of_image < major:
        raise CannotLook(f'the database is Postgres {major}, the image of this script {of_image}: use the script of the version of the server')
    # The names only: docker takes the values from the environment, so no list of processes shows them.
    handed = [part for name in db.env if name.startswith('PG') for part in ('-e', name)]
    root = db.env.get('PGSSLROOTCERT', '')
    mounted = ['-v', f'{root}:{root}:ro'] if root.startswith('/') else []
    return ['docker', 'run', '--rm', '--network', 'host', *handed, *mounted, IMAGE, 'pg_dump']


def write_rows(command, env, snapshot, counters, path):
    """Runs pg_dump over the [snapshot] of a database with these [counters] into [path]. What it says about a failure is not repeated: it
    names the server."""
    with path.open('xb') as file:
        try:
            child = subprocess.Popen([*command, '--data-only', '--no-owner', '--no-privileges', '--quote-all-identifiers', '--encoding=UTF8',
                                      f'--snapshot={snapshot}', *dump_selection(counters)],
                                     env=env, stdin=subprocess.DEVNULL, stdout=file, stderr=subprocess.DEVNULL)
        except OSError as e:
            raise CannotLook(f'pg_dump did not start: {type(e).__name__}') from None
        try:
            child.wait()
        finally:
            # Asked to end, docker ends what runs inside; killed, it would leave it behind.
            if child.poll() is None:
                child.terminate()
                child.wait()
    if child.returncode:
        raise CannotLook('docker did not start the image: is it running?' if command[0] == 'docker' and child.returncode >= 125 else
                         f'pg_dump ended with {child.returncode}: the database was not reached, the connection broke, or the disk is full')


def say_files(known, where):
    """Says how many files the installation has: they are not in a backup."""
    files = [f'{bucket} {n}' for bucket, n in sorted(known['files'].items()) if n]
    print(f"Files, {where}: {', '.join(files)}" if files else 'Files: the installation has none, so there is nothing to copy.')


def out(db, path):
    """Writes the backup of the installation to the new folder [path]."""
    start = time.monotonic()
    with new_folder(path) as folder:
        with db.talk() as talk:
            talk.ask(READ_ONLY + 'set local idle_in_transaction_session_timeout = 0;')
            known = facts(talk)
            there = counted(talk, travelling(known))
            write_rows(pg_dump(db, known['postgres']), db.env, talk.ask('select pg_export_snapshot();')[0], known['counters'], folder / ROWS)
        rows = Rows(folder / ROWS)
        held = rows.counts()
        gaps = [f'{table}: {there.get(table, 0)} rows in the database, {held.get(table, 0)} in the file'
                for table in sorted({*there, *held}) if there.get(table, 0) != held.get(table, 0)]
        if gaps:
            raise Refused(*gaps[:40], 'this is no whole backup: the folder was removed')
        manifest = {**FORMAT, 'sum': rows.sum, 'rows': there, **{name: known[name] for name in ('at', 'schema', 'businesses', 'accounts', 'files', 'rules')}}
        # The last file: a folder without it is no backup.
        (folder / MANIFEST).write_text(json.dumps(manifest, indent=1, sort_keys=True) + '\n')
        size = (folder / ROWS).stat().st_size
    print(f"The backup is whole: {known['businesses']} business(es), {known['accounts']} account(s), {sum(there.values())} rows of "
          f"{sum(map(bool, there.values()))} tables, version {known['schema']}, {size} bytes, {time.monotonic() - start:.1f} s: {path}")
    say_files(known, 'not in it: copy them now, as docs/guides/OPERATIONS.md says')
    print('What else is not in it, and who sets it anew after a restore: docs/guides/OPERATIONS.md, "What is in it, and what is not".')
    print('The folder holds personal data in plain text and is readable by you only. Pack it, and keep it where the server cannot take it along.')


def unfit(manifest, known):
    """Why the backup may not go into this installation, one line each."""
    if known['schema'] != manifest['schema']:
        yield (f"the backup is of version {manifest['schema']} and this installation of version {known['schema']}: make a new one with the "
               f"migrations of version {manifest['schema']}, and update it afterwards")
    if known['businesses'] or known['accounts']:
        yield f"there are {known['businesses']} business(es) and {known['accounts']} account(s) here already: a backup goes only into a new installation"
    missing = sorted(set(manifest['rules']) - set(known['rules']))
    if missing:
        yield f"this installation was not made by the migrations, or not to their end. What the old one had is missing: {', '.join(missing[:20])}"


def bring(db, path):
    """Writes the backup in the folder [path] into the installation, whole or not at all."""
    start = time.monotonic()
    manifest, rows = opened(path)
    with db.talk() as talk:
        talk.ask(WRITE)
        facts(talk)
        # Nobody makes a business between the question and the answer.
        talk.ask('lock table public.workspaces in share row exclusive mode;')
        known = facts(talk)
        reasons = list(unfit(manifest, known))
        tables = travelling(known)
        reasons += [f'{table} does not travel, and the file has rows for it' for table in rows.counts() if table not in tables]
        staying = counters_that_stay(known['counters'])
        reasons += [f'the counter {name} does not travel, and the file has a value for it' for name, *_ in rows.counters if name in staying]
        if reasons:
            raise Refused(*reasons, 'nothing was written')
        own = its_own(talk, known)
        switch_triggers_off(talk)
        # The rows the migrations put there: the backup has them, as they were on the old server.
        talk.ask(f"truncate {', '.join('.'.join(map(quoted, t.split('.'))) for t in tables if t not in ACCOUNTS)} cascade;")
        for block in rows.blocks:
            try:
                for _ in talk.stream(itertools.chain([statement(block)], rows.of(block))):
                    pass
            except CannotLook as e:
                raise CannotLook(f"{block['table']}: {e}; nothing was kept") from None
        now = counted(talk, tables)
        gaps = [f"{table}: {manifest['rows'].get(table, 0)} rows in the backup, {now.get(table, 0)} here"
                for table in sorted({*now, *manifest['rows']}) if now.get(table, 0) != manifest['rows'].get(table, 0)]
        if its_own(talk, known) != own:
            gaps.append('a row that belongs to this installation itself was changed')
        if gaps:
            raise Refused(*gaps[:40], 'nothing was kept')
        # A counter is no part of a transaction, so it moves when everything else is in order.
        for name, value, called in rows.counters:
            talk.ask(f"select setval({literal(f'public.{quoted(name)}')}, {value}, {called});")
        try:
            talk.ask('commit;')
        except CannotLook as e:
            raise CannotLook(f'{e}, at the very end: call it again, it says whether the businesses are there') from None
    print(f"The backup of {manifest['at'][:16].replace('T', ' ')} UTC is in: {manifest['businesses']} business(es), {manifest['accounts']} account(s), every table with its number of rows, {time.monotonic() - start:.1f} s.")
    say_files(manifest, 'as the backup counted them: bring them now')
    print('Nobody signs in yet: docs/guides/OPERATIONS.md, "Restore", says what a person sets anew and what has to be done again.')


def main():
    """Reads the arguments, does the step and turns its end into the exit."""
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    steps = parser.add_subparsers(dest='step', required=True)
    for name, said in (('out', 'write a backup to a new folder'), ('in', 'write a backup into a new installation')):
        step = steps.add_parser(name, help=said)
        step.add_argument('folder')
        step.add_argument('--psql', help='the whole command that reaches a database beside this script, instead of the address')
    args = parser.parse_args()
    stop_cleanly()
    return exit_of('backup', lambda: {'out': out, 'in': bring}[args.step](Database(args.psql, ADDRESS), args.folder))


if __name__ == '__main__':
    sys.exit(main())
