# SPDX-License-Identifier: AGPL-3.0-or-later
"""What the steps of scripts/business_move.py share: the lists of what travels, one session of the database, the folder of a copy.

The lists and the question for columns that may hold a key are read from the pgTAP file (RULE), which compares them with the
catalogue. The address of the database reaches psql through its environment, so no list of processes shows it, and what psql
says about a failure is never repeated: it names the server and may name values.
"""
import base64
import contextlib
import hashlib
import itertools
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import subprocess
import tempfile
import threading
from urllib.parse import parse_qsl, unquote, urlsplit

RULE = Path(__file__).resolve().parents[2] / 'supabase/tests/database/899_what_a_moving_business_takes.sql'
ADDRESS = 'BUSINESS_MOVE_DATABASE_URL'
# What names a member on paper. The rest of a profile is the person's own and stays.
PERSON = ['first_name', 'last_name', 'display_name', 'courtesy', 'company', 'street', 'postal_code', 'city', 'subdivision', 'country_code', 'address']
# One snapshot for the whole session, and no right to write. Row security off: a role it applies to would silently see less.
READ_ONLY = r"""begin transaction isolation level repeatable read read only;
set local standard_conforming_strings = on;
set local row_security = off;
set local statement_timeout = 0;
set local timezone = 'UTC';
set local datestyle = 'ISO, YMD';
set local intervalstyle = 'postgres';
set local bytea_output = 'hex';
set local extra_float_digits = 1;
"""
# The columns of every table by name, for the comparison of two servers.
COLUMNS = """(select jsonb_object_agg(t, c) from (
  select c.relname as t, jsonb_object_agg(a.attname, jsonb_build_array(pg_catalog.format_type(a.atttypid, a.atttypmod), a.attnotnull, a.attgenerated <> '')) as c
    from pg_catalog.pg_class c join pg_catalog.pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') group by c.relname) x)"""


class CannotLook(Exception):
    """No answer: that is never the same as a good one. Exit 2. [state] is the code of the database, if it gave one."""
    state = None


class Refused(Exception):
    """The answer is no; each argument is one line for the operator. Exit 1."""


class Lists:
    """The decisions of the pgTAP file: tables and columns by name, the way to the rows, the stops, what two share, the question for key columns."""

    def __init__(self, text):
        self.text = text
        self.tables, self.columns = self._decisions('tables'), self._decisions('columns')
        self.reached = {name: condition for name, condition in self._lines('reached')}
        self.stops = self._lines('stops')
        self.shared = self._lines('shared')
        self.left = {name: condition for name, condition, _ in self._lines('left')}
        self.flagged = self.block('flagged')
        self.changes = {name.strip(): how for how, names, _ in self._lines('changes') for name in names.split(',')}
        self.keeps_person = {name.strip() for names, _ in self._lines('keeps') for name in names.split(',')}
        self.parents = {name: decision for name, decision in self._decisions('parents').items()}
        self.paths = self._lines('paths')
        self.lifted = [name for name, decision in self._decisions('counters').items() if decision == 'lifted']

    def block(self, tag):
        """What stands between the two dollar tags [tag]."""
        parts = self.text.split(f'${tag}$')
        if len(parts) != 3:
            raise CannotLook(f'{RULE.name} has no single part ${tag}$')
        return parts[1]

    def _lines(self, tag):
        """The lines of a list, each as its fields."""
        return [[field.strip() for field in line.split(' | ')] for line in self.block(tag).splitlines() if line.strip()]

    def _decisions(self, tag):
        """Name to decision."""
        return {name.strip(): decision for decision, names, _ in self._lines(tag) for name in names.split(',')}

    def copied(self):
        """The tables whose rows are in a copy."""
        return sorted(name for name, decision in self.tables.items() if decision in ('travels', 'waits'))

    def undecided(self, columns, flagged):
        """What the database has and no line names: a server that is newer than this script."""
        open_tables = sorted(set(columns) - set(self.tables))
        copied = set(self.copied())
        return open_tables + sorted(name for name in flagged if name.split('.')[0] in copied and name not in self.columns)

    def of_business(self, table, businesses):
        """The rows of [table] that belong to the businesses, an SQL expression for their ids."""
        return self.reached.get(table, 'workspace_id = any(:businesses)').replace(':businesses', businesses)

    def condition(self, table, businesses):
        """The rows of [table] that are in the copy: those of the businesses without the ones that stay behind."""
        belongs = self.of_business(table, businesses)
        return f'({belongs}) and ({self.left[table]}) is not true' if table in self.left else belongs


def lists():
    """The lists as they stand in the pgTAP file."""
    return Lists(RULE.read_text())


def quoted(name):
    """An SQL name."""
    return '"' + name.replace('"', '""') + '"'


def literal(text):
    """An SQL text."""
    return "'" + text.replace("'", "''") + "'"



UNESCAPES = {'b': '\b', 'f': '\f', 'n': '\n', 'r': '\r', 't': '\t', 'v': '\v'}
NULL = '\\N'
# One field, and one whole line, exactly as COPY writes them: no line end inside, and never the line that ends the data.
FIELD = r'(?:(?:[^\\\x00\r\n\t]|\\[\\bfnrtv])*|\\N)'
LINE = re.compile(rf'{FIELD}(?:\t{FIELD})*\n')
ESCAPES = {'\\': '\\\\', '\b': '\\b', '\f': '\\f', '\n': '\\n', '\r': '\\r', '\t': '\\t', '\v': '\\v'}


def in_a_copy(text):
    """[text] as COPY writes it."""
    return re.sub(r'[\\\b\f\n\r\t\v]', lambda m: ESCAPES[m[0]], text)


def value(field):
    """A field of a copy as text, or None."""
    return None if field == NULL else re.sub(r'\\(.)', lambda m: UNESCAPES.get(m[1], m[1]), field)


def field(text):
    """The other way round: [text], or None, as a field of a copy."""
    return NULL if text is None else in_a_copy(str(text))


def as_data(value):
    """SQL for [value] as JSON. It is written in letters and figures only, so no quote, backslash or line break of it can end a
    statement or be read as a command of psql."""
    return f"convert_from(decode('{base64.b64encode(json.dumps(value).encode()).decode()}', 'base64'), 'UTF8')::jsonb"


def plain(text):
    """[text] without control characters, to be printed."""
    return ''.join(c if c.isprintable() else '?' for c in str(text))


def answers(rooms, owner, generated):
    """SQL for what the checks of the app say about the [rooms], asked as their [owner]: how each invoice's signature is judged, what does
    not add up in the books, and the values the server computes itself. One line of JSON, the same on both servers."""
    own = f"array(select m.workspace_id from public.members m where m.user_id = {literal(owner)} and m.is_owner and m.workspace_id = any({rooms}))"
    made = ', '.join(f"{literal(f'{t}.{c}')}, (select md5(coalesce(string_agg(t.id || ' ' || coalesce(t.{quoted(c)}::text, ''), ',' order by t.id), '')) "
                     f'from public.{quoted(t)} t where t.workspace_id = any({rooms}))' for t, c in generated)
    claims = literal(json.dumps({'sub': owner, 'role': 'authenticated'}))
    return f"""do $claims$ begin perform set_config('request.jwt.claims', {claims}, true); end $claims$;
select jsonb_build_object(
  'signatures', (select coalesce(jsonb_object_agg(s.id, s.said), '{{}}') from (
     select i.id, public.verify_invoice_signature(i.id) as said from public.invoices i where i.workspace_id = any({own})) s),
  'books', (select coalesce(jsonb_agg(r.said order by r.said collate "C"), '[]') from (
     select md5(f::text) as said from unnest({own}) w, lateral public.reconcile_workspace(w) f) r),
  'computed', jsonb_build_object({made}))::text;
do $claims$ begin perform set_config('request.jwt.claims', '', true); end $claims$;"""


def computed(columns):
    """The columns the server computes itself: they are not in a copy, only compared."""
    return [(t, c) for t in sorted(columns) for c in sorted(columns[t]) if columns[t][c][2] and 'workspace_id' in columns[t]]


def parts_of(rule, columns):
    """What a copy consists of on a server with these [columns]: per file its name, its columns and their types."""
    parts = []
    for table in rule.copied():
        # A generated column is computed again; one that stays is left out.
        names = [n for n in sorted(columns.get(table, {})) if not columns[table][n][2] and rule.columns.get(f'{table}.{n}') != 'stays']
        parts.append((table, names, [columns[table][n][0] for n in names]))
    return [*parts, ('people', ['member_id', *PERSON], ['uuid'] + ['text'] * len(PERSON))]


class Database:
    """One database, reached by the address of the environment or by a command that runs psql beside it."""

    def __init__(self, command=None, variable=ADDRESS):
        self.variable = variable
        self.env = {k: v for k, v in os.environ.items() if k not in (variable, 'BUSINESS_MOVE_SERVICE_KEY', 'PGHOSTADDR', 'PGSERVICE', 'PGOPTIONS')}
        if command:
            if '://' in command or re.search(r'(password|host|hostaddr)\s*=', command, re.I):
                raise CannotLook(f'--psql is for a command, not for an address; the address goes into {variable}')
            self.psql = shlex.split(command)
            return
        self.psql = ['psql']
        self._address(os.environ.get(variable, ''))

    def _address(self, address):
        """Hands the parts of the address to psql. An address that is wrong is not repeated."""
        if not address:
            raise CannotLook(f'no database: its address is read from {self.variable}')
        try:
            parts = urlsplit(address)
            known = {'PGHOST': parts.hostname, 'PGPORT': str(parts.port or 5432), 'PGUSER': parts.username, 'PGPASSWORD': parts.password,
                     'PGDATABASE': parts.path.lstrip('/')}
            more = dict(parse_qsl(parts.query))
        except ValueError:
            raise CannotLook(f'{self.variable} is not an address of a database') from None
        if parts.scheme not in ('postgres', 'postgresql') or not parts.hostname or set(more) - {'sslmode', 'sslrootcert', 'connect_timeout'}:
            raise CannotLook(f'{self.variable} is not an address of a database, or it has a setting this script does not know')
        self.env.update({k: unquote(v) for k, v in known.items() if v})
        self.env.update({'PG' + k.upper(): v for k, v in more.items()})

    @staticmethod
    def _ended(child, said):
        """Raises with the reason when psql ended with a failure. What it said is not repeated, only the code of the refusal."""
        try:
            if not child.wait(timeout=60):
                return
        except subprocess.TimeoutExpired:
            return
        said.seek(0)
        state = re.search(rb'ERROR:\s+([0-9A-Z]{5})\b', said.read())
        failed = CannotLook(f'the database refused a question (SQLSTATE {state[1].decode()})' if state else
                            f'psql ended with {child.returncode}: the database was not reached, or the connection broke')
        failed.state = state and state[1].decode()
        raise failed from None

    @contextlib.contextmanager
    def talk(self):
        """One session that is asked step by step, so that a step can depend on the answer before it. Nothing is committed unless the
        caller asks for it: when the session ends in any other way, the server undoes the transaction."""
        with tempfile.TemporaryFile() as said:
            try:
                child = subprocess.Popen([*self.psql, '-XqAt', '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=sqlstate'], env=self.env,
                                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=said)
            except OSError as e:
                raise CannotLook(f'psql did not start: {type(e).__name__}') from None
            try:
                yield Talk(child, lambda: self._ended(child, said))
                child.stdin.close()
                with contextlib.suppress(subprocess.TimeoutExpired):
                    child.wait(timeout=10)
            finally:
                child.kill()
                child.wait()
                child.stdout.close()
                with contextlib.suppress(OSError):
                    child.stdin.close()

    @contextlib.contextmanager
    def session(self, sql):
        """Runs [sql] in one session and gives its answer line by line, as bytes. Ends the session whatever happens."""
        with tempfile.TemporaryFile() as said:
            try:
                child = subprocess.Popen([*self.psql, '-XqAt', '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=sqlstate'], env=self.env,
                                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=said)
            except OSError as e:
                raise CannotLook(f'psql did not start: {type(e).__name__}') from None

            def hand_over():
                """Writes the questions while the answers are read: either pipe alone would fill up."""
                with contextlib.suppress(OSError):
                    child.stdin.write(sql.encode())
                with contextlib.suppress(OSError):
                    child.stdin.close()
            writer = threading.Thread(target=hand_over, daemon=True)
            writer.start()
            try:
                try:
                    yield child.stdout
                    child.stdout.read()
                except CannotLook:
                    # Answers that end too early have a reason of their own, and psql knows it.
                    self._ended(child, said)
                    raise
                self._ended(child, said)
            finally:
                if child.poll() is None:
                    child.kill()
                    child.wait()
                child.stdout.close()

    def ask(self, sql):
        """The lines the database answers to [sql], read only."""
        with self.session(READ_ONLY + sql + '\nrollback;\n') as answer:
            return [line.decode().rstrip('\n') for line in answer]


class Talk:
    """The questions and answers of one open session. [ended] says why it ended when an answer does not come."""

    def __init__(self, child, ended):
        self.child, self.ended, self.asked = child, ended, 0

    def _send(self, parts):
        """Writes [parts], text or bytes, one after the other. When no more can come, because the session is gone or a part cannot be
        read, the session is ended: psql would wait for the rest, and with it the one who waits for the answer."""
        try:
            for part in parts:
                self.child.stdin.write(part if isinstance(part, bytes) else part.encode())
            self.child.stdin.flush()
        except (OSError, ValueError):
            self.child.kill()

    def lines(self, *parts):
        """Sends SQL and gives its answer line by line, as bytes. The answer has to be read to its end."""
        return self.stream(parts)

    def stream(self, parts):
        """The same for [parts] that come one by one and need not fit into memory together."""
        self.asked += 1
        mark = f'\\@done {self.asked}'
        writer = threading.Thread(target=self._send, args=(itertools.chain(parts, [f"\n\\echo '\\{mark}'\n"]),), daemon=True)
        writer.start()
        while (line := self.child.stdout.readline()) != f'{mark}\n'.encode():
            if not line:
                self.ended()
                raise CannotLook('the connection ended before the answer')
            yield line
        writer.join()

    def ask(self, sql):
        """The lines the database answers to [sql]."""
        return [line.decode().rstrip('\n') for line in self.lines(sql)]

    def load(self, table, columns, rows):
        """Writes [rows] into [table]. Whoever calls it: each row is looked at here, all of them before the first is sent. One that is not
        exactly one line with a field for each column ends the run, because psql would read what follows it as a command."""
        looked = []
        for row in rows:
            if not LINE.fullmatch(row) or row.count('\t') != len(columns) - 1:
                raise CannotLook(f'a row for {table} is not one whole line: nothing was written')
            looked.append(row)
        try:
            for _ in self.lines(f"copy public.{quoted(table)} ({', '.join(map(quoted, columns))}) from stdin;\n", *looked, '\\.\n'):
                pass
        except CannotLook as e:
            failed = CannotLook(f'{table}: {e}')
            failed.state = e.state
            raise failed from None


class Interrupted(BaseException):
    """The run was told to stop; not an Exception, so nothing on the way takes it for one of its own."""


def stop_cleanly():
    """Turns the signals that end a run into an exception, so that the folder is removed on the way out."""
    def stop(*_):
        raise Interrupted()
    for name in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(name, stop)


@contextlib.contextmanager
def new_folder(path):
    """A folder that was not there, for its owner only. It is removed with all it holds unless the work in it comes to its end."""
    target = Path(path).absolute()
    if not target.parent.is_dir():
        raise Refused(f'{target.parent} is not a folder: the copy gets a new folder in one that is there')
    parent = target.parent.resolve()
    if any((up / '.git').exists() for up in (parent, *parent.parents)):
        raise Refused('the folder lies in a git working tree: personal data does not belong there')
    os.umask(0o077)
    try:
        target.mkdir(mode=0o700)
    except FileExistsError:
        raise Refused(f'{target} is there already: a copy always gets a new folder') from None
    try:
        yield target
    except BaseException:
        # A second signal must not end the removal half way.
        for name in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            signal.signal(name, signal.SIG_IGN)
        shutil.rmtree(target, ignore_errors=True)
        if target.exists():
            print(f'::warning::{target} could not be removed: delete it by hand, it holds personal data')
        raise


def exit_of(name, work):
    """Does the [work] of the script [name] and turns its end into the exit: 0 or what it returns, 1 for a no, 2 when it could not look."""
    try:
        return work() or 0
    except Refused as e:
        for line in e.args:
            print(f'::error::{name}: {plain(line)}')
        return 1
    except CannotLook as e:
        print(f'::error::{name}: could not do it: {plain(e)}')
    except Interrupted:
        print(f'::error::{name}: stopped')
    except Exception as e:  # the text of an unknown error may hold a value of the business
        print(f'::error::{name}: could not do it: {type(e).__name__}')
    return 2


def fingerprint(value):
    """One short text for [value], the same for equal values."""
    return hashlib.sha256(json.dumps(value, sort_keys=True).encode()).hexdigest()
