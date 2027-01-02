# SPDX-License-Identifier: AGPL-3.0-or-later
"""The ids in a copy: the form in which a column of ids has to hold them, how one is found anywhere else, and which of this server a copy
may not name. See scripts/business_move.py for how the steps are called."""
import re

from lib.business_copy import NULL, literal

WRITTEN = re.compile(r'[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}')
# Whatever the database would take for an id: capitals, no hyphens, or one after any four digits. Looking ahead finds an id as well that
# begins inside a longer row of digits.
ANY = re.compile(r'(?=((?:[0-9A-Fa-f]{4}-?){7}[0-9A-Fa-f]{4}))')
ESCAPED = re.compile(r'\\+u([0-9A-Fa-f]{4})')


def ids_in(text):
    """Every id that [text] holds, in the form the database writes. A letter that JSON has as an escape is read as well."""
    plain = ESCAPED.sub(lambda m: chr(int(m[1], 16)), text) if '\\' in text else text
    found = {m.replace('-', '').lower() for t in {text, plain} for m in ANY.findall(t)}
    return {'-'.join((h[:8], h[8:12], h[12:16], h[16:20], h[20:])) for h in found}


def as_written(kind, text):
    """Whether [text], a field of the type [kind], has its ids in the form the database writes. Other types are not judged."""
    if kind not in ('uuid', 'uuid[]') or text in (NULL, '{}'):
        return True
    inside = text[1:-1].split(',') if kind == 'uuid[]' and text[0:1] + text[-1:] == '{}' else [text]
    return all(WRITTEN.fullmatch(i) or kind == 'uuid[]' and i == 'NULL' for i in inside)


def ids(values):
    """SQL for a list of ids."""
    return 'array[' + ', '.join(map(literal, values)) + ']::uuid[]'


class Strangers:
    """The ids of the server [db] that a copy may not hold: every business but the [rooms] of the copy, every account but
    the [own] ones: the owner's, and those of made-up people."""

    def __init__(self, db, rooms, own):
        self.businesses = set(db.ask(f'select id from public.workspaces where id <> all({ids(rooms)});'))
        self.accounts = set(db.ask('select id from auth.users;')) - set(own)

    def among(self, held):
        """What the ids [held] name of this server, in words."""
        if not self.businesses.isdisjoint(held):
            yield 'names another business of this server'
        if not self.accounts.isdisjoint(held):
            yield 'names an account of this server that is not the owner: a business whose people have accounts here is not taken'
