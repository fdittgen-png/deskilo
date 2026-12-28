#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Counts the records that belong to a record of another business.

Most foreign keys between two tables of a business carry workspace_id, so the database keeps both ends in one business. For
the others the functions that write them do; this looks at the result. It asks the catalogue for those keys and counts for
each the rows whose two ends have a different workspace_id. The question and the keys that join two businesses on purpose
stand in the pgTAP file (RULE below), which keeps the list of them.

  python3 -B scripts/links_of_a_business.py DATABASE_URL [--out FILE]
  python3 -B scripts/links_of_a_business.py --psql 'docker exec -i NAME psql -U postgres -d DATABASE'
  python3 -B scripts/links_of_a_business.py DATABASE_URL --write

It reads only, and names the key and the number of rows, never what stands in them. --out keeps the answer as JSON as well.
--write takes the lines nobody needs any more out of the list of the pgTAP file. It adds none, except to an empty list.
Exit 0: every record belongs to its own business. 1: a finding. 2: it could not look, so nothing is proven.
"""
import argparse
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys
import time

RULE = Path(__file__).resolve().parent.parent / 'supabase/tests/database/1490_links_of_a_business.sql'
SECONDS = 300
# Without row_security off, a role that row security applies to would see no row and find nothing wrong.
READ_ONLY = 'begin transaction read only;\nset local row_security = off;\n'


class CannotLook(Exception):
    """The database or the rule gave no answer; that is never the same as a clean one."""


def block(text, tag):
    """What stands between the two dollar tags [tag] of the pgTAP file."""
    parts = text.split(f'${tag}$')
    if len(parts) != 3:
        raise CannotLook(f'{RULE.name} has no single part ${tag}$')
    return parts[1]


def between_businesses(text):
    """The keys that join two businesses on purpose, without their reasons."""
    return {line.split(':')[0].strip() for line in block(text, 'between').splitlines() if line.strip()}


def ask(psql, sql):
    """The rows [psql] answers to [sql], each as the list of its fields."""
    try:
        done = subprocess.run([*psql, '-XqAt', '-v', 'ON_ERROR_STOP=1'], input=sql, text=True, capture_output=True, timeout=SECONDS)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise CannotLook(f'psql gave no answer: {type(e).__name__}') from e
    if done.returncode:
        raise CannotLook('psql: ' + (done.stderr.strip().splitlines() or ['no reason given'])[0])
    return [line.split('|') for line in done.stdout.splitlines() if line]


def open_links(psql, text):
    """The keys that do not carry the business: line, table, table it names, how the columns pair."""
    found = ask(psql, READ_ONLY + block(text, 'catalogue') + ' order by 1;\nrollback;\n')
    if not found:
        raise CannotLook('the catalogue names no such key: this is not the database of the app')
    return found


def counting(links):
    """One query per key: its line, the rows whose ends belong to different businesses, all its rows."""
    name = lambda table: 'public."' + table.replace('"', '""') + '"'
    return READ_ONLY + ''.join(
        f"select '{link}', count(*) filter (where a.workspace_id <> b.workspace_id), count(*)"
        f' from {name(child)} a join {name(parent)} b on {pairs};\n' for link, child, parent, pairs in links) + 'rollback;\n'


def look(psql):
    """Counts every key that is to stay within one business. Returns what it found and how much it saw."""
    start, text = time.monotonic(), RULE.read_text()
    meant = between_businesses(text)
    links = [link for link in open_links(psql, text) if link[0] not in meant]
    rows = ask(psql, counting(links))
    if len(rows) != len(links):
        raise CannotLook(f'{len(links)} keys were asked for and {len(rows)} answered')
    if not any(int(held) for _, _, held in rows):
        raise CannotLook('no key holds a row: an empty database proves nothing')
    return {
        'keys': len(rows), 'held': sum(int(held) > 0 for _, _, held in rows), 'seconds': round(time.monotonic() - start, 1),
        'faults': [f'{link}: {apart}' for link, apart, _ in rows if int(apart)],
    }


def shorten(psql):
    """Takes the lines that no key needs out of the first list and lowers its number. Returns what it says and its exit."""
    text = RULE.read_text()
    old = [line.strip() for line in block(text, 'links').splitlines() if line.strip()]
    found = sorted({link[0] for link in open_links(psql, text)} - between_businesses(text))
    new = [link for link in found if link not in old]
    if old and new:
        return '\n'.join(['Not written. These keys are new; give them their workspace_id, or a line with its reason in the '
                          'second list:', *new]), 1
    number = re.compile(r'(from listed\), )\d+,')
    if len(number.findall(text)) != 1:
        raise CannotLook(f'{RULE.name} does not say how long the list is')
    text = text.replace(f'$links${block(text, "links")}$links$', '$links$\n' + ''.join(link + '\n' for link in found) + '$links$')
    RULE.write_text(number.sub(lambda m: f'{m[1]}{len(found)},', text))
    return f'{RULE.name}: {len(found)} lines, {len(old)} before', 0


def main():
    """Reads the arguments, says the answer and keeps it when asked to."""
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('database_url', nargs='?')
    parser.add_argument('--psql', help='the whole command that reaches the database, instead of its address')
    parser.add_argument('--out', help='also keep the answer in this file, as JSON')
    parser.add_argument('--write', action='store_true', help='shorten the list of the pgTAP file')
    args = parser.parse_args()
    if bool(args.database_url) == bool(args.psql):
        parser.error('name the database by its address or by --psql, one of the two')
    psql = shlex.split(args.psql) if args.psql else ['psql', args.database_url]
    try:
        if args.write:
            said, code = shorten(psql)
            print(said)
            return code
        answer = look(psql)
    except CannotLook as e:
        answer = {'keys': 0, 'held': 0, 'seconds': 0, 'faults': [], 'error': str(e)}
    if args.out:
        Path(args.out).parent.mkdir(parents=True, exist_ok=True)
        Path(args.out).write_text(json.dumps(answer) + '\n')
    if 'error' in answer:
        print('::error::links of a business: could not look: ' + answer['error'])
        return 2
    for fault in answer['faults']:
        print('::error::rows that belong to a record of another business: ' + fault)
    print(f"links of a business: {answer['keys']} keys, {answer['held']} of them with rows, {len(answer['faults'])} with rows of "
          f"two businesses, {answer['seconds']} s")
    return 1 if answer['faults'] else 0


if __name__ == '__main__':
    sys.exit(main())
