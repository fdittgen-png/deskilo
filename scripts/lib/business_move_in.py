# SPDX-License-Identifier: AGPL-3.0-or-later
"""in: writes a copy into the new server, in one transaction. See scripts/business_move.py for how it is called.

The questions of look are asked again here, in the transaction that writes, never taken from an earlier look. The triggers are off for this
session alone, so every other business keeps each trigger and each rule. What the triggers and keys would have looked at is asked before
the commit (business_move_proof.py), and what became of each row is worked out in business_move_rows.py.

The locks. While the rows go in, only the ordinary locks of a writer are held: nobody waits. At the end, for the moment between the last
questions and the commit, the lock on the number of businesses and the one under which a business goes to rest: whoever begins to
write then waits that moment. This side waits two seconds at a time for them, ten times, then gives up and leaves nothing.

A counter of the server is no part of a transaction. It is lifted as the very last thing, by taking numbers one after the other, so it can
never go back whatever others take meanwhile. If the commit fails after it, numbers are skipped and nothing else; the next try finds the
counter high enough.
"""
import json
import time
import uuid

from lib.business_copy import CannotLook, Refused, as_data, field, fingerprint, lists, literal, plain, quoted, value
from lib.business_ids import ids
from lib.business_move_files import bring_files, in_database, service_for
from lib.business_move_look import KEYS, ROOM, Copy, asked, room
from lib.business_move_people import read
from lib.business_move_proof import answered, read_back, tied, without_target
from lib.business_move_rows import NULL, Rows
from lib.business_move_sheet import NEW, of_in, save
from lib.business_move_switch import place_free, print_receipt, take_place

WRITE = """begin transaction isolation level read committed read write;
set local standard_conforming_strings = on;
set local row_security = off;
set local statement_timeout = 0;
set local idle_in_transaction_session_timeout = 0;
set local lock_timeout = '2s';
set local timezone = 'UTC';
set local datestyle = 'ISO, YMD';
set local intervalstyle = 'postgres';
set local bytea_output = 'hex';
set local extra_float_digits = 1;
"""
# More numbers than this are not taken one by one: the operator looks first why the two servers are so far apart.
FAR = 20_000_000


def finished(talk, copy, print_of_copy):
    """The move that brought this very copy, or None."""
    found = talk.ask(f"select id from public.business_moves where workspace_id = any({ids(copy.manifest['businesses'])}) "
                     f'and copy_fingerprint = {literal(print_of_copy)} limit 1;')
    return found[0] if found else None


def codes(talk, copy, done):
    """The codes to join that are not those of the copy: taken there now, or changed by the move [done]."""
    known = {} if 'workspaces' not in copy.tables else {r[0]: r[1] for chunk in copy.rows('workspaces', ['id', 'invite_code']) for r in chunk}
    new = {}
    for business, code in known.items():
        if done:
            new[business] = talk.ask(f'select invite_code from public.workspaces where id = {literal(business)};')[0]
        elif code and talk.ask(f"select 1 from public.workspaces where invite_code = {as_data(code)} #>> '{{}}' union all "
                               f"select 1 from public.retired_invite_codes where code = {as_data(code)} #>> '{{}}';"):
            new[business] = talk.ask('select public.gen_invite_code();')[0]
    return new


def switch_triggers_off(talk):
    """No trigger and no key runs for this transaction. Where the server does not allow that, nothing has been written yet."""
    try:
        talk.ask('set local session_replication_role = replica;')
    except CannotLook as e:
        if e.state in ('42501', '55P02'):
            raise Refused('this server does not let its operator switch the triggers off for one transaction (session_replication_role), '
                          'and without that no business can come in: nothing was written') from None
        raise


def note_the_move(talk, rows, print_of_copy):
    """Writes what the server keeps of the move: where from, each record, the people and the rows that wait for them. Triggers run again."""
    line = lambda *values: '\t'.join(map(field, values)) + '\n'
    talk.ask('set local session_replication_role = origin;')
    counts = json.dumps(rows.counts, sort_keys=True)
    connections = json.dumps(rows.copy.manifest['connections'], sort_keys=True)
    talk.load('business_moves', ['id', 'workspace_id', 'from_server', 'from_network_id', 'copy_fingerprint', 'row_counts', 'connections'],
              [line(rows.move, r, rows.copy.manifest['server'], rows.network[r], print_of_copy, counts, connections) for r in rows.rooms])
    talk.load('record_origins', ['move_id', 'workspace_id', 'table_name', 'record_id'], (line(rows.move, room, table, value(record)) for room, table, record in rows.origins))
    known = lambda old: (rows.accounts[old], 'now') if old in rows.accounts else (None, None)
    talk.load('moved_people', ['move_id', 'workspace_id', 'old_user_id', 'member_id', 'new_user_id', 'confirmed_at', 'code_print'],
              (line(rows.move, room, value(old), value(member), *known(old), rows.prints.get(member)) for room, old, member in rows.people()))
    taken = talk.ask(f'select public.business_move_codes_problem({ids(rows.rooms)});')[0]
    if taken:
        raise Refused(f'{taken}: nothing was written')
    talk.load('moved_people_places', ['move_id', 'workspace_id', 'table_name', 'record', 'column_name', 'old_user_id'],
              (line(rows.move, room, table, json.dumps(record), column, value(old)) for room, table, record, column, old in rows.places))
    talk.load('moved_rows_waiting', ['move_id', 'workspace_id', 'table_name', 'old_user_id', 'record'],
              (line(rows.move, room, table, value(old), json.dumps(record)) for room, table, old, record in rows.waiting))


def lay_to_rest(talk, rows):
    """Takes the lock on the number of businesses and the one of the rest, asks once more for room, and says that the business rests.
    Whoever began to write before has ended by then, so there is no moment in which somebody finds the business awake."""
    rooms = ids(rows.rooms)
    talk.ask(f"""do $locks$ begin
  for i in 1..10 loop
    begin
      perform pg_advisory_xact_lock(hashtextextended('instance.max_businesses', 0));
      perform public.business_rest_lock({rooms});
      exit;
    exception when others then
      if i = 10 then raise; end if;
      perform pg_sleep(1);
    end;
  end loop;
end $locks$;""")
    now = json.loads(talk.ask(ROOM)[0])
    full = list(room({**now, 'count': now['count'] - 1}))
    if full:
        raise Refused(*full)
    talk.ask(f"insert into public.businesses_at_rest (workspace_id, reason) select r, 'arrived' from unnest({rooms}) r;")


def lift(talk, rows):
    """Lifts each counter of the list to the value of the old server, never down. Returns those that moved."""
    lifted = []
    held = rows.copy.manifest['sequences']
    for name in rows.copy.rule.lifted:
        short = f"greatest(0, {held[name]} - coalesce((select last_value from pg_catalog.pg_sequences where schemaname = 'public' and sequencename = {literal(name)}), 0))"
        far = int(talk.ask(f'select {short};')[0])
        if far > FAR:
            raise Refused(f'{name} is {far} numbers behind the old server, more than this script takes: look first why')
        if far:
            talk.ask(f"select count(nextval('public.{quoted(name)}')) from generate_series(1, {far});")
            lifted.append(name)
    return lifted


def faults_of(talk, rows, keys):
    """Every question before the commit. A row that differs is named first: the others only follow from it."""
    made = sorted({new for t in ('members', 'suppliers') for new in persons(rows, t)})
    return (tied(talk, rows.copy.rule, ids(rows.rooms)) or read_back(talk, rows)
            or without_target(talk, rows, keys, made) + answered(talk, rows))


def refuse_faults(faults, end):
    """Ends the run when something differs: the server undoes all of it."""
    if faults:
        raise Refused(*faults[:40], end)


def figures_fit(talk, copy, there, print_of_copy, faults, end):
    """Refuses the [faults], and figures that are not those of the old server: then the sheet that marks them stays in the folder. Returns
    the text of a sheet without a mark, to be written once the business is in."""
    try:
        text, apart = of_in(talk, copy, there, print_of_copy)
    except CannotLook:
        # Rows that do not fit together may have no figures; the fault says why.
        refuse_faults(faults, end)
        raise
    if apart:
        path = save(copy.folder, NEW, text)
        faults = [*faults[:39], f"the sheet for the owner differs from the old server in {', '.join(apart[:20])}: {path}"]
    refuse_faults(faults, end)
    return text


def say_sheet(copy, text):
    """Writes the sheet of the new server into the folder of the copy and says where it is."""
    print(f'The sheet for the owner: {save(copy.folder, NEW, text)}. Its figures are those of the old server.')


def files_first(db, copy, owner, print_of_copy):
    """Brings the files before the transaction of the rows begins, once the questions of look have found nothing. A break from here to the
    commit leaves files below a folder no business owns, and nothing else. Returns how many were written."""
    service = service_for(copy.held)
    if not service:
        return 0
    done = finished(db, copy, print_of_copy)
    if not done:
        missing, _, _ = asked(db, copy, owner)
        if missing:
            raise Refused(*missing, 'does not fit: nothing was written')
        # The rows are read into the transaction again and tell it what they hold.
        copy.tables = {}
    return bring_files(db, service, copy, done)


def bring(db, path, owner, people=None):
    """Writes the copy into the server, or compares it when it is there already. Returns the exit."""
    start = time.monotonic()
    copy = Copy(path, lists())
    copy.people = read(people)
    print_of_copy = fingerprint(copy.manifest)
    if copy.manifest['move'] and not finished(db, copy, print_of_copy):
        place_free(db, copy.manifest)
    brought = files_first(db, copy, owner, print_of_copy)
    with db.talk() as talk:
        talk.ask(WRITE)
        done = finished(talk, copy, print_of_copy)
        missing, notes, there = asked(talk, copy, owner)
        if not done and missing:
            raise Refused(*missing, 'does not fit: nothing was written')
        if not there['owner']:
            raise Refused(missing[-1])
        if done and not copy.tables:
            copy.fits_catalogue(there)
        keys = [json.loads(line) for line in talk.ask(KEYS)]
        rows = Rows(copy, there, keys, done or str(uuid.uuid4()), owner, codes(talk, copy, done))
        if done:
            for table in rows.tables():
                for _ in rows.written(table):
                    pass
            sheet = figures_fit(talk, copy, there, print_of_copy, faults_of(talk, rows, keys),
                                f'the move {done} is finished, but the business is no longer as it came: nothing was written')
            print(f'already here: move {done}, every row as in the copy; nothing was written')
            if copy.manifest['move']:
                print_receipt(copy.manifest, print_of_copy)
            say_sheet(copy, sheet)
            return 0
        if rows.pair and int(talk.ask(f"select count(*) from public.workspaces where pair_id::text = {as_data(rows.pair)} #>> '{{}}';")[0]):
            raise Refused('another business of this server has the same pair of rooms: nothing was written')
        switch_triggers_off(talk)
        for table in rows.tables():
            talk.load(table, rows.written_columns(table), rows.written(table))
        people = sorted({new for t in ('members', 'suppliers') for new in persons(rows, t)})
        talk.load('directory_people', ['id'], (f'{p}\n' for p in people))
        sheet = figures_fit(talk, copy, there, print_of_copy, faults_of(talk, rows, keys), 'the server is as before: nothing was kept')
        note_the_move(talk, rows, print_of_copy)
        lay_to_rest(talk, rows)
        if copy.manifest['move']:
            take_place(talk, copy.manifest, rows.move, print_of_copy)
        if in_database(talk, copy.held) != len(copy.held):
            raise Refused('files of the business went away meanwhile: nothing was written, call it again')
        lifted = lift(talk, rows)
        try:
            talk.ask('commit;')
        except CannotLook as e:
            raise CannotLook(f'{e}, at the very end: call it again, it says whether the business is there') from None
    filled = [t for t, n in rows.counts.items() if n]
    print(f'arrived: move {rows.move}, {sum(rows.counts.values())} rows of {len(filled)} tables, each read back and compared, {time.monotonic() - start:.1f} s')
    if copy.held:
        print(f'{len(copy.held)} file(s), each read back and compared; {brought} of them written now.')
    print('It is at rest: nobody writes to it, no job runs for it, nothing is sent in its name. The old server is as before.')
    print(f'{len({old for _, old, _ in rows.people()} - set(rows.accounts))} person(s) come without a sign-in; {len(rows.waiting)} row(s) wait for their person.')
    if rows.prints:
        print('After the start each of them confirms with the own code, which they read on the old server once it has let the business go.')
    if copy.manifest['move']:
        print_receipt(copy.manifest, print_of_copy)
    for line in [*notes, *(f'{name} was lifted to the value of the old server' for name in lifted)]:
        print(f'  to know: {plain(line)}')
    say_sheet(copy, sheet)
    return 0


def persons(rows, table):
    """The new ids of the people that the rows of [table] name."""
    return (rows._changed(table, 'person_id', r) for r in rows.records(table) if r['person_id'] != NULL)
