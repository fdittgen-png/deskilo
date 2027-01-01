# SPDX-License-Identifier: AGPL-3.0-or-later
"""The folder of a backup: rows.sql, the rows as pg_dump writes them, and manifest.json, which says what they are. See scripts/backup.py
for how the steps are called.

Of rows.sql only the blocks of rows and the counters are used, and every other line has to be one that pg_dump writes around them. So
nothing in the file reaches the database as a statement, or psql as a command."""
import hashlib
import json
from pathlib import Path
import re

from lib.business_copy import CannotLook, Refused, quoted

ROWS, MANIFEST = 'rows.sql', 'manifest.json'
FORMAT = {'format': 'deskilo.backup', 'format_version': 1}
BLOCK = re.compile(rb'COPY "(public|auth)"\."(\w+)" \(((?:"[^"]+"(?:, )?)+)\) FROM stdin;\n')
COUNTER = re.compile(rb"SELECT pg_catalog\.setval\('\"public\"\.\"(\w+)\"', (\d+), (true|false)\);\n")
# What pg_dump writes around the rows: comments, its settings, and the word that keeps psql from reading commands.
AROUND = re.compile(rb"(--.*|SET \w+ = [^;]+;|SELECT pg_catalog\.set_config\('search_path', '', false\);|\\(un)?restrict \w+)?\n")
# Where psql stops reading rows. No row looks like this: pg_dump writes a backslash as two.
END = (b'\\.\n', b'\\.\r\n')
# How the rows of a table begin in a dump of any origin, and how a table or a function does.
ANY_ROWS = re.compile(rb'(COPY .* FROM stdin;|INSERT INTO ["\w]+\.)')
ANY_SCHEMA = re.compile(rb'CREATE (TABLE|SCHEMA|TYPE|(OR REPLACE )?FUNCTION) ')


class Rows:
    """What stands in rows.sql: per table its block of rows, the counters, and the check sum of the whole."""

    def __init__(self, path):
        self.path, self.blocks, self.counters = path, [], []
        digest, at, inside = hashlib.sha256(), 0, None
        with open(path, 'rb') as file:
            for number, line in enumerate(file, 1):
                digest.update(line)
                at += len(line)
                if inside:
                    if line in END:
                        inside = None
                    else:
                        inside['rows'] += 1
                elif found := BLOCK.fullmatch(line):
                    schema, table, columns = (part.decode() for part in found.groups())
                    inside = {'table': f'{schema}.{table}', 'columns': columns, 'start': at, 'rows': 0}
                    self.blocks.append(inside)
                elif found := COUNTER.fullmatch(line):
                    self.counters.append((found[1].decode(), int(found[2]), found[3].decode()))
                elif not AROUND.fullmatch(line):
                    raise CannotLook(f'line {number} of {ROWS} is none that a backup has')
        if inside:
            raise CannotLook(f"{ROWS} ends in the middle of the rows of {inside['table']}")
        self.sum = digest.hexdigest()

    def counts(self):
        """Table to number of rows."""
        return {block['table']: block['rows'] for block in self.blocks}

    def of(self, block):
        """The rows of one [block], line by line."""
        with open(self.path, 'rb') as file:
            file.seek(block['start'])
            for _ in range(block['rows']):
                yield file.readline()
        yield END[0]


def statement(block):
    """The start of the statement that takes the rows of the [block]."""
    return f"copy {'.'.join(map(quoted, block['table'].split('.')))} ({block['columns']}) from stdin;\n"


def no_backup(path):
    """Refuses the file [path], in words: what it is instead of a backup of this script."""
    with open(path, 'rb') as file:
        schema = rows = False
        for line in file:
            schema = schema or bool(ANY_SCHEMA.match(line))
            rows = rows or bool(ANY_ROWS.match(line))
    if rows:
        raise Refused(f'{path} holds rows, but not from this script: no version and no numbers stand beside them, so nobody could tell '
                      'whether they are whole. Keep the file and make a backup with "out"')
    if schema:
        raise Refused(f'{path} holds the schema only: the tables and functions, and not one row. It is no backup. No person, no booking '
                      'and no invoice is in it')
    raise Refused(f'{path} is no backup of this script: "in" takes the folder that "out" has written')


def opened(path):
    """The manifest and the rows of the backup in the folder [path], looked at from the first line to the last."""
    folder = Path(path)
    if folder.is_file():
        no_backup(folder)
    if not (folder / ROWS).is_file():
        raise Refused(f'{folder} is no folder of a backup: there is no {ROWS} in it')
    if not (folder / MANIFEST).is_file():
        no_backup(folder / ROWS)
    try:
        manifest = json.loads((folder / MANIFEST).read_text())
        known = {name: manifest[name] for name in FORMAT} == FORMAT and all(name in manifest for name in ('schema', 'rows', 'rules', 'files', 'sum', 'at'))
    except (ValueError, KeyError, TypeError):
        known = False
    if not known:
        raise CannotLook(f'{MANIFEST} is not one that this script writes')
    rows = Rows(folder / ROWS)
    if rows.sum != manifest['sum']:
        raise CannotLook(f'{ROWS} is not the file the backup was made with: it was changed or cut short')
    return manifest, rows
