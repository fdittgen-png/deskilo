# SPDX-License-Identifier: AGPL-3.0-or-later
"""look: says what is missing before a copy fits on a server. See scripts/business_move.py for how it is called.

The copy comes from another operator, so nothing in it is trusted. The names of tables and columns and their types come from the
lists and from the catalogue of the server looked at; the manifest is only compared with them, before the first statement that
carries a value of the copy. The values go in as data (as_data).
"""
import hashlib
import json
import os
from pathlib import Path
import stat

from lib.business_copy import COLUMNS, CannotLook, as_data, fingerprint, lists, literal, parts_of, plain, quoted, value
from lib.business_ids import Strangers, as_written, ids_in
from lib.business_manifest import whole
from lib.business_move_files import files_fit, said_missing, service_for, whole_files, without_file
from lib.business_move_people import problems, read

# So many rows go into one question, and so many bytes are a manifest: one million, and 300 for each file of the business.
ROWS, MANIFEST = 5000, 64_000_000
# Unique values that get a new one when the business is written there: worth a word at most, no obstacle.
MADE_ANEW = {'workspaces (invite_code)': 'the code to join is taken there: the business gets a new one, printed ones have to be replaced',
             'workspaces (network_id)': None, 'guest_participation_audit (id)': None}
# Parents that are no fixed list of the server: people and groups are made again or left before.
NOT_A_LIST = {'auth.users', 'directory_people', 'organisations'}
# The unique indexes that are not kept per business: table, its columns, the expressions, the condition, whether empty equals empty.
INDEXES = """select jsonb_build_array(c.relname,
    (select jsonb_agg(a.attname) from pg_catalog.pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and (a.attnum = any(i.indkey) or exists (
       select 1 from pg_catalog.pg_depend d where d.classid = 'pg_class'::regclass and d.objid = i.indexrelid and d.refobjid = c.oid and d.refobjsubid = a.attnum))),
    (select jsonb_agg(pg_catalog.pg_get_indexdef(i.indexrelid, k, true) order by k) from generate_series(1, i.indnkeyatts) k),
    pg_catalog.pg_get_expr(i.indpred, i.indrelid), i.indnullsnotdistinct)::text
  from pg_catalog.pg_index i join pg_catalog.pg_class c on c.oid = i.indrelid
 where c.relnamespace = 'public'::regnamespace and i.indisunique
   and not exists (select 1 from pg_catalog.pg_attribute a where a.attrelid = c.oid and a.attname = 'workspace_id' and a.attnum = any(i.indkey))
 order by c.relname, i.indexrelid;"""
# Every key: table, its columns, the table it names, the columns there.
KEYS = """select jsonb_build_array(t.relname,
    (select jsonb_agg(a.attname order by k.o) from unnest(c.conkey) with ordinality k(n, o) join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.n),
    case n.nspname when 'public' then p.relname else n.nspname || '.' || p.relname end,
    (select jsonb_agg(a.attname order by k.o) from unnest(c.confkey) with ordinality k(n, o) join pg_catalog.pg_attribute a on a.attrelid = c.confrelid and a.attnum = k.n))::text
  from pg_catalog.pg_constraint c join pg_catalog.pg_class t on t.oid = c.conrelid and t.relnamespace = 'public'::regnamespace
  join pg_catalog.pg_class p on p.oid = c.confrelid join pg_catalog.pg_namespace n on n.oid = p.relnamespace
 where c.contype = 'f' order by 1;"""
# Whether the server takes one more business.
ROOM = """select jsonb_build_object('new_businesses', public.setting_value(null, 'instance.new_businesses') #>> '{}',
  'limit', public.setting_value(null, 'instance.max_businesses') #>> '{}', 'count', public.instance_business_count())::text;"""


def regular(path):
    """The size of the file [path]; a link, a folder or nothing at all is no file of a copy."""
    try:
        info = os.lstat(path)
    except OSError:
        info = None
    if not info or not stat.S_ISREG(info.st_mode):
        raise CannotLook(f'the copy has no file {path.name}: make a new copy')
    return info.st_size


class Copy:
    """A folder that out has finished. Everything the manifest says is compared before any of it is used."""

    def __init__(self, path, rule):
        self.folder, self.rule = Path(path), rule
        self.manifest = self._manifest()
        self.schema, self.files = self.manifest['schema'], sum(self.manifest['files_not_here'].values())
        self.names = [*rule.copied(), 'people']
        self._files()
        self._rooms()
        self.held = self.manifest['files'] or []
        whole_files(self.folder, self.held, regular)
        # What the values are is known once the server has said it: see fits_catalogue.
        self.tables = {}
        # The old sign-ins of made-up people and their new ones: see business_move_people.py.
        self.people = {}

    def _manifest(self):
        """The manifest, if each of its parts is of the kind it has to be and its fingerprint is that of its columns."""
        file = self.folder / 'manifest.json'
        if not os.path.lexists(file):
            raise CannotLook('the folder has no manifest, so it is no finished copy: make a new one')
        if regular(file) > MANIFEST:
            raise CannotLook('the manifest is longer than any this script writes')
        try:
            m = json.loads(file.read_text(encoding='utf-8'))
            if type(m) is dict and m.get('format') != 6:
                raise CannotLook('the copy was made by another version of this script')
            good = whole(m)
            same = good and fingerprint(m['columns']) == m['fingerprint']
        except (OSError, ValueError, KeyError, TypeError, AttributeError, RecursionError):
            good = False
        if not good:
            raise CannotLook('the manifest is not one this script writes: make a new copy')
        if not same:
            raise CannotLook('the fingerprint in the manifest is not that of its columns: make a new copy')
        return m

    def _files(self):
        """Compares the files with the lists and the check sums. Only names the lists expect are opened, and no link is followed."""
        held, place = self.manifest['tables'], self.folder / 'tables'
        if set(held) != set(self.names):
            raise CannotLook('the tables of the copy are not those of the lists: use the script of the same version')
        if place.is_symlink() or not place.is_dir():
            raise CannotLook('the copy has no folder with its tables: make a new copy')
        if {f.name for f in place.iterdir()} != {f'{t}.copy' for t in self.names if held[t]['rows']}:
            raise CannotLook('the files of the copy are not those its manifest counts: make a new copy')
        for table in self.names:
            if not held[table]['rows']:
                continue
            regular(place / f'{table}.copy')
            digest, rows, fields = hashlib.sha256(), 0, set()
            try:
                with open(place / f'{table}.copy', encoding='utf-8', newline='\n') as file:
                    for line in file:
                        digest.update(line.encode())
                        rows += 1
                        fields.add(line.count('\t') + 1)
            except UnicodeDecodeError:
                raise CannotLook(f'{table} is no text: make a new copy') from None
            if digest.hexdigest() != held[table]['sha256'] or rows != held[table]['rows'] or fields != {len(held[table]['columns'])}:
                raise CannotLook(f'{table} is not as it was copied: make a new copy')

    def _rooms(self):
        """Refuses a manifest that lists other businesses than the rows bring. The folders of the files follow from this list."""
        held, rooms = self.manifest['tables']['workspaces'], set()
        if held['rows'] and 'id' in held['columns']:
            place = held['columns'].index('id')
            with open(self.folder / 'tables' / 'workspaces.copy', encoding='utf-8', newline='\n') as file:
                rooms = {line.rstrip('\n').split('\t')[place] for line in file}
        if not rooms == set(self.manifest['businesses']) == set(self.manifest['figures']['rooms']):
            raise CannotLook('the businesses of the manifest are not the businesses of its rows: make a new copy')

    def fits_catalogue(self, there):
        """Takes the columns and their types from the server and refuses a copy that says anything else. Same schema number only."""
        ours, theirs = self.manifest['columns'], there['columns']
        if ours != theirs:
            other = sorted(t for t in theirs if ours.get(t) != theirs[t]) or ['a table the server does not have']
            raise CannotLook('the same schema number, but not the columns of this server; compare the migrations of both: ' + ', '.join(other[:10]))
        if set(self.manifest['sequences']) != set(there['sequences']):
            raise CannotLook('the same schema number, but not the sequences of this server')
        for table, names, types in parts_of(self.rule, theirs):
            held = self.manifest['tables'][table]
            if held['columns'] != names or held['types'] != types:
                raise CannotLook(f'the manifest describes {table} otherwise than this server: make a new copy')
            if held['rows']:
                self.tables[table] = {'columns': names, 'types': types}

    def holds(self, table, columns):
        """Whether the copy has rows of [table] with all these columns."""
        return table in self.tables and set(columns) <= set(self.tables[table]['columns'])

    def named(self):
        """Each field of the copy that holds ids, as it came: its column and the ids. A column of ids holds them as the database writes
        them, or the copy is refused: the same id in another form would be missed by whoever compares it."""
        for table, held in self.tables.items():
            digest = hashlib.sha256()
            with open(self.folder / 'tables' / f'{table}.copy', encoding='utf-8', newline='\n') as file:
                for line in file:
                    digest.update(line.encode())
                    for name, kind, text in zip(held['columns'], held['types'], line.rstrip('\n').split('\t')):
                        if not as_written(kind, text):
                            raise CannotLook(f'{table}.{name} holds an id in a form no copy has: make a new copy')
                        found = ids_in(text)
                        if found:
                            yield f'{table}.{name}', found
            if digest.hexdigest() != self.manifest['tables'][table]['sha256']:
                raise CannotLook(f'{table} changed while it was read: start again')

    def rows(self, table, columns):
        """The distinct values of [columns], up to ROWS at a time, as text or None. Rows without any value are left out."""
        places, seen, chunk = [self.tables[table]['columns'].index(c) for c in columns], set(), []
        with open(self.folder / 'tables' / f'{table}.copy', encoding='utf-8', newline='\n') as file:
            for line in file:
                fields = line.rstrip('\n').split('\t')
                row = tuple(fields[p] for p in places)
                if row in seen or all(f == '\\N' for f in row):
                    continue
                seen.add(row)
                chunk.append([value(f) for f in row])
                if len(chunk) == ROWS:
                    yield chunk
                    chunk = []
        if chunk:
            yield chunk

    def as_rows(self, table, columns, chunk):
        """SQL for these values, each as the type of its column."""
        kinds = dict(zip(self.tables[table]['columns'], self.tables[table]['types']))
        typed = ', '.join(f'(r.v ->> {n})::{kinds[c]} as {quoted(c)}' for n, c in enumerate(columns))
        return f'(select {typed} from jsonb_array_elements({as_data(chunk)}) r(v))'


def taken(copy, indexes):
    """One question per unique index and chunk: how many of its values the server has already."""
    for table, columns, keys, condition, empty_counts in indexes:
        if not copy.holds(table, columns):
            continue
        chosen = 'select ' + ', '.join(f'{key} as k{n}' for n, key in enumerate(keys))
        where = f' where {condition}' if condition else ''
        same = ' and '.join(f"x.k{n} {'is not distinct from' if empty_counts else '='} c.k{n}" for n in range(len(keys)))
        for chunk in copy.rows(table, columns):
            yield (f"{table} ({', '.join(keys)})", f'select count(*) from ({chosen} from public.{quoted(table)} t{where}) x '
                   f'join ({chosen} from {copy.as_rows(table, columns, chunk)} t{where}) c on {same};')


def unknown(copy, keys):
    """One question per key to a list of the server and chunk: how many values that list does not have."""
    for table, columns, parent, there in keys:
        if parent in copy.names or parent in NOT_A_LIST or not copy.holds(table, columns):
            continue
        same = ' and '.join(f'x.{quoted(b)} = c.{quoted(a)}' for a, b in zip(columns, there))
        filled = ' and '.join(f'c.{quoted(a)} is not null' for a in columns)
        for chunk in copy.rows(table, columns):
            yield (f"{table} ({', '.join(columns)}) names entries of {parent} the server does not have",
                   f'select count(*) from {copy.as_rows(table, columns, chunk)} c where {filled} and not exists '
                   f'(select 1 from public.{quoted(parent)} x where {same});')


def counted(db, asked):
    """Asks all in one session and adds up the chunks of one subject. Returns the subjects with a number above none."""
    asked = list(asked)
    answers = db.ask('\n'.join(sql for _, sql in asked)) if asked else []
    if len(answers) != len(asked):
        raise CannotLook('the server left a question open')
    total = {}
    for (subject, _), n in zip(asked, answers):
        total[subject] = total.get(subject, 0) + int(n)
    return {subject: n for subject, n in total.items() if n}


def versions(copy, there):
    """What to do when the two databases are not of the same version."""
    if there['schema'] < copy.schema:
        yield f"the server has schema {there['schema']}, the copy {copy.schema}: bring the server to the same version"
    elif there['schema'] > copy.schema:
        yield f"the server has schema {there['schema']}, the copy {copy.schema}: bring the old server to the same version, then copy again"


def room(there):
    """What keeps the server from taking one more business. A test room counts with its business."""
    if there['new_businesses'] == 'closed':
        yield 'the server takes no new businesses: its operator opens it'
    if there['limit'] is not None and there['count'] + 1 > int(there['limit']):
        yield f"the server is full: {there['count']} of {there['limit']} businesses; its operator makes room"


def strangers(db, copy, owner):
    """What the copy, as it came and before anything of it is changed, names of this server that is not its own."""
    # A made-up person may have kept the id of their sign-in; any other new id has no business in a copy.
    here = Strangers(db, copy.manifest['businesses'], {owner, *(new for old, new in copy.people.items() if old == new)})
    return sorted({f'{place} {said}' for place, held in copy.named() for said in here.among(held)})


def inside(db, copy, owner):
    """What the server says to the rows of the copy: room, ids and names. Returns what is missing and what is good to know."""
    rows = lambda sql: [json.loads(line) for line in db.ask(sql)]
    missing, notes = [*strangers(db, copy, owner), *problems(db, copy, owner), *room(rows(ROOM)[0])], []
    same = counted(db, taken(copy, rows(INDEXES)))
    if 'workspaces (id)' in same:
        # Every other id is taken as well then; one line says it.
        return ['this business, or its test room, is on the server already'], notes
    for subject, n in same.items():
        if subject not in MADE_ANEW:
            missing.append(f'{subject}: {n} value(s) are taken there by another record; one of the two has to change')
        elif MADE_ANEW[subject]:
            notes.append(MADE_ANEW[subject])
    missing += [f'{subject}: {n}' for subject, n in counted(db, unknown(copy, rows(KEYS))).items()]
    return missing, notes


def asked(db, copy, owner):
    """All that keeps the copy from fitting on the server that [db] asks, and what is good to know. Returns the server's facts as well."""
    there = json.loads(db.ask(f"select jsonb_build_object('schema', (select max(version) from public.deskilo_schema_version), 'columns', {COLUMNS}, "
                              "'server', public.installation_id(), 'sequences', (select coalesce(jsonb_agg(sequencename), '[]') from pg_catalog.pg_sequences where schemaname = 'public'), "
                              "'owner', exists (select 1 from auth.users u where u.id::text = " + literal(owner or '') +
                              " and u.email_confirmed_at is not null and to_jsonb(u) ->> 'deleted_at' is null))::text;")[0])
    missing, notes = list(versions(copy, there)), []
    if missing:
        notes.append('room, ids and names are looked at once both servers have the same version')
    else:
        copy.fits_catalogue(there)
        missing, notes = inside(db, copy, owner)
    if not there['owner']:
        missing.append('no confirmed sign-in with the user id given as --owner: the owner signs up on the server first' if owner else
                       "the owner's sign-in on the server is not named: the owner signs up there, then --owner USER_ID")
    if copy.files:
        notes.append(f'{copy.files} files of the business are not in the copy: they are missing here too')
    if copy.tables and copy.manifest['files'] is not None:
        notes += said_missing(without_file(copy.rule, copy.folder, copy.manifest['tables'], copy.held))
    return missing, notes, there


def look(db, path, owner, people=None):
    """Compares the copy with the server and prints what is missing. Returns the exit: 0 fits, 1 does not."""
    copy = Copy(path, lists())
    copy.people = read(people)
    service = service_for(copy.held)
    missing, notes, _ = asked(db, copy, owner)
    if service:
        more, said = files_fit(service, copy)
        missing, notes = missing + more, notes + said
    for line in missing:
        print(f'- {plain(line)}')
    for line in notes:
        print(f'  to know: {plain(line)}')
    print(f'does not fit yet: {len(missing)} point(s)' if missing else
          'fits: the server has the same version, room and the owner, and none of the ids and names of the copy')
    return 1 if missing else 0
