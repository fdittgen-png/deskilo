# SPDX-License-Identifier: AGPL-3.0-or-later
"""What each row of a copy becomes on the new server. See scripts/business_move.py for how the steps are called.

A copy comes from another person's server. Each line is taken apart here and only a line that COPY itself could have written goes on;
the names of tables and columns come from the lists and the catalogue of this server. What changes on the way stands in one list of the
pgTAP file ("changes"); every other field goes on as it is. The same rows are worked out again for a second run, so nothing here is drawn
by chance: what is made anew follows from the id of the move.
"""
from collections import Counter
import hashlib
import json
import uuid

from lib.business_copy import LINE, NULL, CannotLook, Refused, field, in_a_copy, value
from lib.business_ids import ids_in

STAMPS = ('created_by_user', 'modified_by_user')
# The tables this move writes itself; the lines of earlier moves travel like any other.
OF_THE_MOVE = ('business_moves', 'record_origins', 'moved_people', 'moved_people_places', 'moved_rows_waiting')
# The parts of an address a member without a sign-in has.
IDENTITY = ('courtesy', 'first_name', 'last_name', 'company', 'street', 'postal_code', 'city', 'country_code', 'subdivision')


def printed(line):
    """A short print of one row."""
    return hashlib.sha256(line).digest()[:16]


class Rows:
    """The rows of [copy] as the move [move] writes them, for the owner with the sign-in [owner] on a server with these facts."""

    def __init__(self, copy, there, keys, move, owner, codes):
        self.copy, self.columns, self.move, self.owner, self.codes = copy, there['columns'], move, owner, codes
        self.changes, self.server = copy.rule.changes, there['server']
        self.old_owner = copy.manifest['owner']
        # Whose sign-in of the new server is known from the start: the owner's, and those of made-up people.
        self.accounts = {**copy.people, self.old_owner: owner}
        self.rooms = copy.manifest['businesses']
        self.live = self.rooms[0]
        # Columns that name a business, by their key or by their name.
        self.names_business = {(t, c) for t, names, parent, _ in keys if parent == 'workspaces' for c in names} | {
            (t, 'workspace_id') for t in self.columns if 'workspace_id' in self.columns[t]}
        # Rows behind a parent that waits, by the table of the parent: they wait with it.
        self.behind = {t: (names[0], parent) for t, names, parent, _ in keys
                       if len(names) == 1 and copy.rule.tables.get(t) == 'waits' and copy.rule.tables.get(parent) == 'waits'}
        self.expected, self.counts = {}, {}
        self.old_users, self.waiting, self.waiting_ids, self.places, self.origins = set(), [], set(), [], []
        self.known_people = set()
        self._people()
        self.prints = self._prints()

    def lines(self, table):
        """The fields of each row of [table], after a look at the line as a whole."""
        if table not in self.copy.tables:
            return
        digest = hashlib.sha256()
        with open(self.copy.folder / 'tables' / f'{table}.copy', encoding='utf-8', newline='\n') as file:
            for line in file:
                digest.update(line.encode())
                if not LINE.fullmatch(line):
                    raise CannotLook(f'{table} has a line no copy has: make a new copy')
                yield line[:-1].split('\t')
        if digest.hexdigest() != self.copy.manifest['tables'][table]['sha256']:
            raise CannotLook(f'{table} changed while it was read: start again')

    def records(self, table):
        """Each row of [table] as a dictionary of its fields."""
        names = self.copy.manifest['tables'][table]['columns']
        return (dict(zip(names, fields)) for fields in self.lines(table))

    def _people(self):
        """Reads who the members are, and which rooms the copy has: at most two, of one business, as the manifest says."""
        rooms = list(self.records('workspaces'))
        pairs = {r['pair_id'] for r in rooms}
        if {r['id'] for r in rooms} != set(self.rooms) or len(rooms) > 2 or len(pairs) != 1 or len(rooms) == 2 and pairs == {NULL}:
            raise CannotLook('the copy does not hold one business with its test room: make a new copy')
        self.live = min(rooms, key=lambda r: (r.get('environment') != 'prod', r['id']))['id']
        self.pair = value(pairs.pop())
        self.network = {r['id']: value(r['network_id']) or '' for r in rooms}
        self.members = {r['id']: r for r in self.records('members')}
        self.named = {r['member_id']: {k: value(v) or '' for k, v in r.items()} for r in self.records('people')}
        self.identified = {r['member_id'] for r in self.records('managed_identities')}
        self.known_people = {r['old_user_id'] for r in self.records('moved_people')}
        if not self.old_owner or not any(m['user_id'] == self.old_owner and m['is_owner'] == 't' for m in self.members.values()):
            raise Refused('the copy names no owner with a sign-in: on the old server the business gets an owner first, then copy again')

    def _prints(self):
        """The SHA-256 of the code of each member, as the old server made them: one for a person, whatever rooms they are in. A copy
        that is no last one has none."""
        prints = (self.copy.manifest['move'] or {}).get('people', {})
        whose = {}
        for member, said in prints.items():
            user = self.members.get(member, {}).get('user_id', NULL)
            if user == NULL or whose.setdefault(said, user) != user:
                raise CannotLook('the codes of the copy are not those of its members: make a new last copy')
        if len(set(whose.values())) != len(whose):
            raise CannotLook('the copy has two codes for one person: make a new last copy')
        return prints

    def _without_sign_in(self, member):
        """Whether the name and address of [member] have to come from the old sign-in."""
        user = self.members[member]['user_id']
        return member in self.named and user != NULL and user not in self.accounts

    def _name(self, member, held):
        """The name of a member who comes without a sign-in; one that stands there already is kept."""
        if value(held) or member not in self.named or not self._without_sign_in(member):
            return held
        p = self.named[member]
        return field((p['display_name'] or f"{p['first_name']} {p['last_name']}").strip() or p['company'])

    def _identities(self, names):
        """The addresses of members who come without a sign-in and have none of their own yet, as rows of managed_identities."""
        made = in_a_copy(self.copy.manifest['made_at'].replace('T', ' ').replace('Z', '+00'))
        for member in sorted(set(self.named) & set(self.members) - self.identified):
            if not self._without_sign_in(member):
                continue
            p = self.named[member]
            p['street'] = p['street'] or ', '.join(p['address'].split('\n'))
            # The order in which the database writes the parts, so that the row is read back as it was written.
            identity = {k: p[k].strip()[:254] for k in sorted(IDENTITY, key=lambda k: (len(k), k)) if p[k].strip()}
            row = {**self.members[member], 'member_id': member, 'identity': in_a_copy(json.dumps(identity, ensure_ascii=False)),
                   'created_datetime': made, 'modified_datetime': made, 'created_by_user': NULL, 'modified_by_user': NULL}
            yield [row.get(n, NULL) for n in names]

    def _changed(self, table, name, record):
        """What the field [name] of [record] becomes on the new server."""
        how, held = self.changes.get(f'{table}.{name}'), record[name]
        if how == 'empty':
            return NULL
        if how == 'owner':
            return self.owner
        if how == 'person':
            return self.accounts.get(held, NULL)
        if how == 'people':
            return held if held == NULL else str(uuid.uuid5(uuid.UUID(self.move), held))
        if how == 'name':
            return self._name(record['id'], held)
        if how == 'taken':
            return field(self.codes.get(record['id'])) if self.codes.get(record['id']) else held
        if how == 'anew' and name.endswith('network_id'):
            return f"{self.server}:{record['id'] if table == 'workspaces' else record['workspace_id']}"
        if f'{table}.{name}' == 'remote_business_links.state':
            return held if held == 'ended' else 'waiting_us'
        if f'{table}.{name}' == 'accounting_connections.status':
            return held if held == 'revoked' else 'expired'
        return held

    def _room(self, table, record):
        """The room of a record. Whatever names a business names one of the two rooms, or the row is not of this business."""
        for name in (c for t, c in self.names_business if t == table and c in record):
            if record[name] not in self.rooms and not (record[name] == NULL and name != 'workspace_id'):
                raise Refused(f'{table}.{name} names a business that is not the one of the copy: nothing was written')
        return record.get('workspace_id', record['id'] if table == 'workspaces' else self.live)

    def _waits(self, table, record, names):
        """Whether a row cannot be without its person, or without a parent that waits. Returns that and the old sign-in."""
        for name in names:
            if self.changes.get(f'{table}.{name}') == 'person' and self.columns[table][name][1] and record[name] not in self.accounts:
                return True, record[name]
        if table in self.behind:
            column, parent = self.behind[table]
            return (parent, record[column]) in self.waiting_ids, NULL
        return False, NULL

    def written(self, table):
        """The lines for [table] as they are written. On the way it notes who and what is met, and what to read back."""
        names = self.copy.manifest['tables'][table]['columns']
        kept, prints = self.written_columns(table), Counter()
        people = [n for n in names if self.changes.get(f'{table}.{n}') in ('person', 'owner')]
        # A whole record kept as JSON names its business and its members beside a sign-in, and nobody can tell them apart there.
        noted = [n for n in names if f'{table}.{n}' in self.copy.rule.keeps_person and table not in OF_THE_MOVE and self.columns[table][n][0] != 'jsonb']
        keyed = [n for n in names if n in ('id', 'member_id') or n.endswith('_id') and self.columns[table][n][1]]
        rows = 0
        for record in self.records(table):
            rows += 1
            room = self._room(table, record)
            for n in (*people, *noted, *STAMPS):
                self.old_users |= ids_in(record.get(n, NULL))
            waits, person = self._waits(table, record, names)
            if waits:
                self.waiting.append((room, table, person, {n: value(record[n]) for n in names}))
                self.waiting_ids.add((table, record.get('id')))
                continue
            for n in people:
                # The place of a made-up person is filled already, and nobody confirms it later.
                if record[n] != NULL and record[n] not in self.copy.people:
                    self.places.append((room, table, {k: value(record[k]) for k in (['id'] if 'id' in names else keyed) if k != n}, n, record[n]))
            if self.columns[table].get('id', [''])[0] == 'uuid' and table not in OF_THE_MOVE:
                self.origins.append((room, table, record['id']))
            line = '\t'.join(self._changed(table, n, record) for n in kept) + '\n'
            prints[printed(line.encode())] += 1
            yield line
        for fields in self._identities(names) if table == 'managed_identities' else ():
            line = '\t'.join(fields) + '\n'
            prints[printed(line.encode())] += 1
            yield line
        self.expected[table], self.counts[table] = prints, rows

    def written_columns(self, table):
        """The columns that are written: a number the server counts itself is left to it."""
        names = self.copy.manifest['tables'][table]['columns']
        return [n for n in names if not (self.changes.get(f'{table}.{n}') == 'anew' and self.columns[table][n][0] == 'bigint')]

    def tables(self):
        """The tables with something to write, a row behind another one after it."""
        names = [t for t in self.copy.names if t != 'people' and (t in self.copy.tables or t == 'managed_identities')]
        return sorted(names, key=lambda t: (t in self.behind, t))

    def people(self):
        """Who the old sign-ins were: one line for each room in which one is a member, else one for the live room."""
        member = {}
        for m in self.members.values():
            if m['user_id'] != NULL:
                member.setdefault(m['user_id'], []).append((m['workspace_id'], m['id']))
        for old in sorted(self.old_users - (self.known_people - set(member))):
            for room, who in member.get(old, [(self.live, NULL)]):
                yield room, old, who
