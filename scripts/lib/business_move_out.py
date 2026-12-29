# SPDX-License-Identifier: AGPL-3.0-or-later
"""out: writes one business to a new folder. See scripts/business_move.py for how it is called."""
from datetime import timedelta
import hashlib
import json
import re
import time
import uuid

from lib.business_copy import COLUMNS, PERSON, READ_ONLY, CannotLook, Refused, answers, computed, fingerprint, in_a_copy, lists, literal, new_folder, parts_of, quoted
from lib.business_files import ADDRESS, KEY, Service, moment_of
from lib.business_move_files import after_the_rest, enough_room, fetch_all, note_missing
from lib.business_move_look import MANIFEST
from lib.business_move_sheet import OLD, of_out, printable, question as figures_question, save
from lib.business_move_switch import begin_last, end_last, figures



def stored(table, secret):
    """SQL for the values of [table].config whose key c.key is a secret one."""
    return (f"select c.value from public.{table} p, jsonb_each_text(case jsonb_typeof(p.config) when 'object' then p.config else '{{}}' end) c "
            f'where {secret}')


# Every value this server keeps as a secret, wherever it stands; read into memory only, to look for it in the copy.
SECRETS = ("select coalesce(jsonb_agg(distinct v), '[]')::text from (select decrypted_secret as v from vault.decrypted_secrets union all "
           + ' union all '.join([stored('payment_credentials', 'public.payment_config_is_secret(c.key)'),
                                 stored('einvoice_credentials', 'public.einvoice_config_is_secret(c.key)'),
                                 stored('counter_tse_connections', 'c.key = any(public.counter_tse_secret_keys())'),
                                 'select code from public.business_move_codes']) + ") s where v <> '';")
# From LONG characters on a value is looked for inside a text; a shorter one only as the whole of a text, or every figure would match.
LONG, SHORT = 8, 4


def facts(rule, business):
    """The ids of the business and its test or live room as SQL, and the question for all that has to be known before a row is read."""
    room = f'(select pair_id from public.workspaces where id = {literal(business)})'
    businesses = f'array(select id from public.workspaces where id = {literal(business)} or pair_id = {room})'
    stops = ' union all '.join(
        f"select {n} as n, {literal(said)} as said where exists (select 1 from public.{quoted(table)} where {condition.replace(':businesses', businesses)})"
        for n, (table, condition, said) in enumerate(rule.stops))
    left = ', '.join(f'{literal(table)}, (select count(*) from public.{quoted(table)} where ({rule.of_business(table, businesses)}) and ({condition}))'
                     for table, condition in rule.left.items())
    return businesses, f"""select jsonb_build_object(
  'now', now(),
  'schema', (select max(version) from public.deskilo_schema_version),
  'server', public.installation_id(),
  'columns', {COLUMNS},
  'flagged', (select coalesce(jsonb_agg(f.name order by f.name), '[]') from ({rule.flagged}) f(name)),
  'businesses', to_jsonb({businesses}),
  'owner', (select m.user_id from public.members m join public.workspaces w on w.id = m.workspace_id
             where w.id = any({businesses}) and m.is_owner and m.user_id is not null
             order by (w.environment = 'prod') desc, (m.user_id = w.created_by) desc, m.created_datetime, m.id limit 1),
  'at_rest', (select coalesce(jsonb_agg(jsonb_build_object('business', r.workspace_id, 'since', r.rested_at, 'reason', r.reason, 'rights_used', r.rights_used)
                                        order by r.workspace_id), '[]') from public.businesses_at_rest r where r.workspace_id = any({businesses})),
  'written_at_rest', to_jsonb(public.records_of_access_at_rest()),
  'stops', (select coalesce(jsonb_agg(s.said order by s.n), '[]') from (
    {stops}
    union all select {len(rule.stops)} + o.n, o.said from public.business_move_unfinished({businesses}) with ordinality o(said, n)) s),
  'left', jsonb_build_object({left}),
  'connections', public.business_connections_here({businesses}),
  'sequences', (select coalesce(jsonb_object_agg(sequencename, coalesce(last_value, 0)), '{{}}') from pg_catalog.pg_sequences where schemaname = 'public'),
  'files', (select coalesce(jsonb_object_agg(bucket_id, n), '{{}}') from (
    select bucket_id, count(*) as n from storage.objects
     where bucket_id <> 'avatars' and replace(lower(btrim(split_part(name, '/', 1), '{{}}')), '-', '') = any(select replace(b::text, '-', '') from unnest({businesses}) b)
     group by bucket_id) f)
)::text;"""


def part(answer, name):
    """The one line of the part [name], which has to come next."""
    if answer.readline().decode().rstrip('\n') != f'\\@{name}':
        raise CannotLook(f'the database did not answer {name}')
    try:
        return json.loads(answer.readline())
    except ValueError:
        raise CannotLook(f'the answer to {name} is not whole') from None


def may_go(rule, known):
    """Refuses a business that is not there or is tied to another, and a database with tables no line decides about."""
    open_names = rule.undecided(known['columns'], known['flagged'])
    if open_names:
        raise CannotLook('nobody decided yet whether these travel; use the script of the same version as the server: ' + ', '.join(open_names[:20]))
    if not known['businesses']:
        raise Refused('there is no business with this id')
    if known['stops']:
        raise Refused(*(f'the business cannot be copied yet: {said}' for said in known['stops']))


class Search:
    """Looks for the stored secrets in the lines of a copy. It remembers where one stands, never which."""

    def __init__(self, secrets):
        def forms(s):
            """The ways [s] can stand in a file: as it is, or inside JSON."""
            return {in_a_copy(f) for f in (s, json.dumps(s)[1:-1], json.dumps(s, ensure_ascii=False)[1:-1])}
        self.whole = {form for s in secrets if SHORT <= len(s) < LONG for form in forms(s)}
        self.unsought = sum(len(s) < SHORT for s in secrets)
        inside = [re.escape(form) for s in secrets if len(s) >= LONG for form in forms(s)]
        both = inside + [re.escape(form) for form in self.whole]
        self.inside = re.compile('|'.join(inside)) if inside else None
        self.any = re.compile('|'.join(both)) if both else None
        self.found = set()

    def line(self, table, names, types, text):
        """Looks at one row of [table]."""
        if not self.any or not self.any.search(text):
            return
        for name, kind, field in zip(names, types, text.split('\t')):
            if (self.inside and self.inside.search(field)
                    or kind.startswith(('text', 'character')) and field in self.whole
                    or kind.startswith('json') and any(f'"{form}"' in field for form in self.whole)):
                self.found.add(f'{table}.{name}')


def questions(rule, known, businesses):
    """Per part of the copy: its name, its columns with their types, and the query for its rows."""
    people = ('select m.id, ' + ', '.join(f'p.{n}' for n in PERSON) +
              f' from public.members m join public.profiles p on p.id = m.user_id where m.workspace_id = any({businesses})')
    return [(table, names, types, people if table == 'people' else
             f"select {', '.join(map(quoted, names))} from public.{quoted(table)} where {rule.condition(table, businesses)}")
            for table, names, types in parts_of(rule, known['columns'])]


def read_rows(answer, parts, folder, search):
    """Writes one file per part that has rows. Returns what the manifest says of each."""
    held = {}
    if answer.readline().decode() != f'\\@{parts[0][0]}\n':
        raise CannotLook('the rows did not come')
    for (table, names, types, _), after in zip(parts, [p[0] for p in parts[1:]] + ['end']):
        rows, digest, file = 0, hashlib.sha256(), None
        try:
            # No row starts like this line: COPY doubles every backslash.
            for line in iter(answer.readline, f'\\@{after}\n'.encode()):
                if not line:
                    raise CannotLook(f'the connection ended in {table}')
                file = file or open(folder / 'tables' / f'{table}.copy', 'xb')
                file.write(line)
                digest.update(line)
                rows += 1
                search.line(table, names, types, line.decode().rstrip('\n'))
        finally:
            if file:
                file.close()
        held[table] = {'rows': rows, 'columns': names, 'types': types, 'sha256': digest.hexdigest()}
    return held


def report(folder, manifest, missing, unsought, seconds):
    """Says what lies in the folder, what does not, and when to delete it. [missing] are the lines about files that are not there."""
    filled = [t for t in manifest['tables'].values() if t['rows']]
    size = sum(f.stat().st_size for f in folder.rglob('*') if f.is_file())
    print(f"{folder}: {len(manifest['businesses'])} business(es), {sum(t['rows'] for t in filled)} rows of {len(filled)} tables, {size} bytes, {seconds:.1f} s")
    if manifest['files'] is None:
        print(f"The files are missing: {sum(manifest['files_not_here'].values())} (plans, pictures, bank statements, invoices). "
              f'They come along when {ADDRESS} and {KEY} are given.')
    else:
        print(f"{len(manifest['files'])} files of the business are in it, {sum(f['size'] for f in manifest['files'])} bytes.")
    for line in missing:
        print(f'  to know: {line}')
    print('Not in it: keys, codes, devices and sign-ins, and the pictures people have of themselves or gave to a group.')
    for table, rows in manifest['left_behind'].items():
        if rows:
            print(f'{table}: {rows} rows stay behind and are set up again on the new server.')
    if unsought:
        print(f'{unsought} stored secret(s) of fewer than {SHORT} characters could not be looked for.')
    print('The folder holds personal data in plain text: names, addresses, invoices, notes. Only your user can read it.')
    print('Delete it as soon as you have looked, at the latest when the business has moved.')


def out(db, business, path, place=None):
    """Copies the business to the new folder [path] and says what lies there. With a [place] it is the last copy, made for that place."""
    start, rule, service = time.monotonic(), lists(), Service.of_environment()
    businesses, question = facts(rule, business)
    mark = lambda name: f"\\echo '\\\\@{name}'\n"
    with new_folder(path) as folder:
        with db.session(READ_ONLY + mark('facts') + question + '\nrollback;\n') as answer:
            known = part(answer, 'facts')
        may_go(rule, known)
        if place and known['files'] and not service:
            raise Refused(f'the last copy takes the files along: give {ADDRESS} and {KEY}')
        move = begin_last(db, business, place) if place else None
        if service:
            enough_room(service, known['businesses'], folder)
        parts = questions(rule, known, businesses)
        (folder / 'tables').mkdir(mode=0o700)
        rooms = 'array[' + ', '.join(map(literal, known['businesses'])) + ']::uuid[]'
        # The stock is valued for one moment, on both servers the same: the next whole second, so that what was just booked counts.
        figures_at = f"{moment_of(known['now']) + timedelta(seconds=1):%Y-%m-%dT%H:%M:%SZ}"
        asked = answers(rooms, known.get('owner') or str(uuid.UUID(int=0)), computed(known['columns']))
        # The same facts once more, now in the snapshot of the rows: what changed in between would not fit the queries.
        with db.session(READ_ONLY + mark('facts') + question + '\n' + mark('secrets') + SECRETS + '\n' +
                        mark('answers') + asked + '\n' + mark('figures') + figures_question(rule, known['columns'], known['businesses'], figures_at) + '\n' + ''.join(
                f'{mark(table)}copy ({query}) to stdout;\n' for table, _, _, query in parts) + mark('end') + 'rollback;\n') as answer:
            now, asked_at = part(answer, 'facts'), time.monotonic()
            if any(now[k] != known[k] for k in ('schema', 'columns', 'businesses', 'stops', 'owner') if k in known):
                raise CannotLook('the server changed while it was read: start again')
            search = Search(part(answer, 'secrets'))
            said, seen = part(answer, 'answers'), printable(part(answer, 'figures'))
            held = read_rows(answer, parts, folder, search)
        if search.found:
            raise Refused(*(f'{name} holds a value this server keeps as a secret: take it out there, change the key, then copy again'
                            for name in sorted(search.found)))
        buckets = service.buckets() if service else {}
        files, listed_at, missing = None, None, []
        if service:
            files, listing, began = fetch_all(service, now['businesses'], folder, now['files'], buckets)
            # By the clock of the database, which also says when the rest began.
            moment = moment_of(now['now']) + timedelta(seconds=began - asked_at)
            listed_at = moment.strftime('%Y-%m-%dT%H:%M:%SZ')
            missing = note_missing(rule, folder, held, files) + after_the_rest(listing, now['at_rest'], f'{moment:%Y-%m-%dT%H:%M:%SZ}')
        manifest = {
            'connections': now['connections'], 'files': files, 'buckets': buckets, 'files_listed_at': listed_at, 'format': 6, 'figures': seen, 'move': move, 'owner': now.get('owner'), 'answers': said, 'made_at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()), 'server': now['server'], 'schema': now['schema'],
            'fingerprint': fingerprint(now['columns']), 'columns': now['columns'], 'businesses': now['businesses'],
            'sequences': now['sequences'], 'files_not_here': {} if service else now['files'], 'left_behind': now['left'], 'tables': held,
            # Who rested when this was read, and the tables that grow at rest all the same: a comparison of two copies expects
            # no other difference. A copy of a business that did not rest is a rehearsal: what is written afterwards is missing in it.
            'at_rest': now['at_rest'], 'written_at_rest': now['written_at_rest'],
        }
        said = json.dumps(manifest, indent=1, sort_keys=True)
        if len(said) > MANIFEST:
            raise CannotLook('the business has more files than a manifest holds')
        with open(folder / 'manifest.json', 'x') as file:
            file.write(said)
        print_of_copy = fingerprint(json.loads(said))
        sheet = save(folder, OLD, of_out(manifest, print_of_copy))
        report(folder, manifest, missing, search.unsought, time.monotonic() - start)
        if move:
            end_last(db, move, print_of_copy, *figures(manifest))
        print(f'The sheet for the owner: {sheet}. It holds counts and sums, to be compared with the one that in writes.')
