# SPDX-License-Identifier: AGPL-3.0-or-later
"""clear: takes away a business that came in and has not started, so that a rehearsal can be repeated. See scripts/business_move.py for how
it is called.

Only the business of the named move, only while it still rests as "arrived", and only after its name was typed. The triggers are off for
this one transaction, because posted records refuse a delete and nothing of them ever counted here. Before the commit the tool asks that
every other row of every table is still there and that no key anywhere leads to something that is gone. It holds the locks of a writer on
the rows it takes away and none on a table: nobody waits. The counters of the server stay as high as they are.

The files go after the rows, by the list of the copy that this move brought. A break in between leaves files below a folder nobody owns;
the same call again, or clear-files, takes them away."""
from lib.business_copy import CannotLook, Refused, fingerprint, lists, literal, quoted
from lib.business_ids import ids
from lib.business_move_files import clear_files, files_of, service_for
from lib.business_move_in import WRITE, switch_triggers_off
from lib.business_move_look import Copy
from lib.business_move_switch import close_place, show_hand_back, step, the_pass

# Every key to a table of the business that lies in a table which does not travel, and what the key does when its record goes.
KEPT_KEYS = """select t.relname, a.attname, c.confdeltype::text
  from pg_catalog.pg_constraint c join pg_catalog.pg_class t on t.oid = c.conrelid and t.relnamespace = 'public'::regnamespace
  join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
 where c.contype = 'f' and c.confrelid = 'public.workspaces'::regclass and cardinality(c.conkey) = 1 order by 1, 2;"""
# One question for every key of the database: how many rows name a record that is not there.
LOOSE = """select format('select %L, count(*) from %s c where %s and not exists (select 1 from %s p where %s);', c.conrelid::regclass || ' (' || c.conname || ')', c.conrelid::regclass,
    (select string_agg(format('c.%I is not null', a.attname), ' and ') from unnest(c.conkey) k join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = k),
    c.confrelid::regclass,
    (select string_agg(format('p.%I = c.%I', b.attname, a.attname), ' and ') from unnest(c.conkey, c.confkey) k(n, m)
       join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.n join pg_catalog.pg_attribute b on b.attrelid = c.confrelid and b.attnum = k.m))
  from pg_catalog.pg_constraint c join pg_catalog.pg_class t on t.oid = c.conrelid and t.relnamespace = 'public'::regnamespace
 where c.contype = 'f' and c.confrelid = any (array[%s]::regclass[]);"""


def rooms_of(talk, move):
    """The rooms the move brought, if they are still as they arrived."""
    rooms = talk.ask(f'select workspace_id from public.business_moves where id = {literal(move)} order by 1;')
    if not rooms:
        raise Refused('there is no such move on this server')
    awake = int(talk.ask(f"select count(*) from unnest({ids(rooms)}) r where not exists (select 1 from public.businesses_at_rest b "
                         "where b.workspace_id = r and b.reason = 'arrived');")[0])
    later = int(talk.ask(f'select count(*) from public.business_moves m where m.workspace_id = any({ids(rooms)}) and m.id <> {literal(move)} '
                         f'and m.moved_at >= (select max(n.moved_at) from public.business_moves n where n.id = {literal(move)});')[0])
    if awake or later:
        raise Refused('this business has started here, or came with a later move: only one that arrived and never started is taken away')
    return rooms


def take_away(talk, rule, rooms):
    """Deletes the rows of the rooms, the rows behind a parent first. Returns how many went from each table."""
    columns = {line.split('|')[0] for line in talk.ask("select table_name from information_schema.columns where table_schema = 'public' group by 1;")}
    here, gone = ids(rooms), {}
    copied = [t for t in rule.copied() if t in columns]
    made = talk.ask(f'select person_id from public.members where workspace_id = any({here}) union select person_id from public.suppliers '
                    f'where workspace_id = any({here}) and person_id is not null;')
    delete = lambda table, where: int(talk.ask(f'with d as (delete from public.{quoted(table)} where {where} returning 1) select count(*) from d;')[0])
    for table, column, action in (line.split('|') for line in talk.ask(KEPT_KEYS)):
        if table in copied:
            continue
        where = f'{quoted(column)} = any({here})'
        if action == 'c':
            gone[table] = gone.get(table, 0) + delete(table, where)
        elif action == 'n':
            talk.ask(f'update public.{quoted(table)} set {quoted(column)} = null where {where};')
    behind = [t for t in copied if t in rule.reached and t != 'workspaces']
    # A row behind a row behind the business goes before its parent does.
    behind.sort(key=lambda t: (not t.startswith('message_'), t))
    for table in [*behind, *(t for t in copied if t not in rule.reached), 'workspaces']:
        gone[table] = gone.get(table, 0) + delete(table, rule.of_business(table, here))
    if made:
        gone['directory_people'] = delete('directory_people', f'id = any({ids(made)}) and not exists (select 1 from public.members m where m.person_id = '
                                          'directory_people.id) and not exists (select 1 from public.suppliers s where s.person_id = directory_people.id)')
    return gone


def counts(talk):
    """How many rows every table has."""
    tables = talk.ask("select relname from pg_catalog.pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' order by relname;")
    answers = talk.ask('\n'.join(f'select count(*) from public.{quoted(t)};' for t in tables))
    return dict(zip(tables, map(int, answers)))


def files_away(db, folder):
    """clear-files: takes away the files of the copy in [folder] that lie on the server without their business. Returns the exit."""
    copy = Copy(folder, lists())
    return clear_files(db, service_for(copy.held), copy)


def of_this_move(talk, move, rooms, copy, leave):
    """Refuses when the files of the business would stay behind unsaid, or when [copy] is not the one this move brought."""
    if copy and talk.ask(f'select distinct copy_fingerprint from public.business_moves where id = {literal(move)};') != [fingerprint(copy.manifest)]:
        raise Refused('this move did not bring the copy in that folder: nothing was taken away')
    left = files_of(talk, rooms)
    if left and not copy and not leave:
        raise Refused(f'{left} file(s) of it lie on this server: name the folder of its copy with --folder, or say --leave-files')


def clear(db, move, folder=None, leave=False):
    """Takes the business of the move [move] away, once its name was typed, and then the files of its copy in [folder]. Returns the exit."""
    rule = lists()
    copy = Copy(folder, rule) if folder else None
    service = service_for(copy.held) if copy else None
    if copy and not db.ask(f'select 1 from public.business_moves where id = {literal(move)};'):
        print('the rows of this move are gone already')
        return clear_files(db, service, copy)
    with db.talk() as talk:
        # One view of the data for the whole run: what others write meanwhile is not counted, and not touched.
        talk.ask(WRITE.replace('read committed', 'repeatable read'))
        place, good = talk.ask(f'select id from public.business_places where move_id = {literal(move)};'), None
        if place:
            good = the_pass()
            close_place(talk, place[0], good)
        rooms = rooms_of(talk, move)
        of_this_move(talk, move, rooms, copy, leave)
        name = talk.ask(f"select name from public.workspaces where id = any({ids(rooms)}) order by (environment = 'prod') desc, id limit 1 for update;")[0]
        try:
            typed = input('This takes the arrived business away from this server. Type its name: ')
        except EOFError:
            typed = ''
        print()
        if typed != name:
            raise Refused('that is not its name: nothing was taken away')
        switch_triggers_off(talk)
        before = counts(talk)
        gone = take_away(talk, rule, rooms)
        after = counts(talk)
        faults = [f'{t}: {before[t] - after[t]} row(s) went, {gone.get(t, 0)} belong to the business' for t in before if before[t] - after[t] != gone.get(t, 0)]
        parents = ', '.join(literal(f'public.{t}') for t in [*(t for t in rule.copied() if t in before), 'directory_people'])
        loose = [line.split('|') for line in talk.ask('\n'.join(talk.ask(LOOSE.replace('array[%s]', f'array[{parents}]'))))]
        faults += [f'{key}: {n} row(s) would name something that is gone' for key, n in loose if int(n)]
        if faults:
            raise Refused(*faults[:40], 'the server is as before: nothing was taken away')
        try:
            talk.ask('commit;')
        except CannotLook as e:
            raise CannotLook(f'{e}, at the very end: call it again, it says whether the move is still there') from None
    print(f'taken away: {sum(gone.values())} rows; every other row of the server is there, and no key leads to one that is gone')
    if place:
        show_hand_back(db, place[0], good)
    return clear_files(db, service, copy) if copy else 0


def hand_back(db, place, folder=None, leave=False):
    """hand-back: closes the place for good, takes its copy away when one lies there, and shows the code for the old server."""
    found = db.ask(f'select m.id from public.business_places p join public.business_moves m on m.id = p.move_id where p.id = {literal(place)} limit 1;')
    if found:
        return clear(db, found[0], folder, leave)
    good = the_pass()
    step(db, f'business_move_hand_back({good}, {literal(place)})')
    show_hand_back(db, place, good)
    return 0
