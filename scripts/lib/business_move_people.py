# SPDX-License-Identifier: AGPL-3.0-or-later
"""The made-up people of an example business: whose sign-in of the new server each of them is from the start. See scripts/business_move.py.

A person of a real business says with their own code who they are (business_move_switch.py), and nobody can say it for them. An example that
visitors look at has nobody who could: its people are invented, and their accounts stand on a name of the internet that no mail can reach.
Only for those the operator may say it, in a file with one line for each person: the old sign-in, a space, the new one. The copy must be one
that was made for no place, so the business can never start, and every sign-in named, the owner's as well, must be of that kind.
"""
from pathlib import Path

from lib.business_copy import CannotLook, literal
from lib.business_ids import WRITTEN, ids

# Names kept for examples for good (RFC 2606, RFC 6761): nobody can own one, so no mail arrives and nobody signs in by a link.
MADE_UP = r'@(([a-z0-9-]+\.)*(invalid|test|example)|example\.(com|net|org))$'
MANY = 500


def read(path):
    """The pairs of the file [path]: the old sign-in and the new one. Without a file there are none."""
    if path is None:
        return {}
    try:
        lines = Path(path).read_text(encoding='utf-8').splitlines()
    except (OSError, ValueError):
        raise CannotLook('the file of the example people cannot be read') from None
    pairs = [line.split() for line in lines if line.strip()]
    if not pairs or len(pairs) > MANY or not all(len(p) == 2 and all(map(WRITTEN.fullmatch, p)) for p in pairs):
        raise CannotLook('the file of the example people has one line for each of them: the old user id, a space, the new one')
    people = dict(pairs)
    if len(people) != len(pairs) or len(set(people.values())) != len(pairs):
        raise CannotLook('the file of the example people names a sign-in twice')
    return people


def problems(db, copy, owner):
    """What keeps the people of [copy] from being those of the file, in words without an id or an address."""
    if not copy.people:
        return
    if copy.manifest['move']:
        yield 'this copy was made for a place, so its people confirm with their own codes: no file of example people'
    if copy.manifest['owner'] in copy.people or owner in copy.people.values():
        yield "the file of the example people names the owner's sign-in: that one is given as --owner"
    members = {user for chunk in copy.rows('members', ['user_id']) for user, in chunk} if copy.holds('members', ['user_id']) else set()
    unknown = len(set(copy.people) - members)
    if unknown:
        yield f'the file of the example people: {unknown} old sign-in(s) are not of a member of this business'
    asked = [*copy.people.values(), *([owner] if owner else [])]
    good = int(db.ask(f"select count(*) from auth.users u where u.id = any({ids(asked)}) and u.email_confirmed_at is not null "
                      f"and to_jsonb(u) ->> 'deleted_at' is null and lower(u.email) ~ {literal(MADE_UP)};")[0])
    if good != len(asked):
        yield (f'{len(asked) - good} of the sign-ins named, the owner\'s included, are not there, not confirmed, or not made up: '
               'each has to end in .invalid, .test or .example')
