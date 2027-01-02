# SPDX-License-Identifier: AGPL-3.0-or-later
"""What is asked before a business that came in is kept: with the triggers off, neither a key nor a rule of the app looked at it.
See scripts/business_move.py for how the steps are called. What is found is said as a table and a number, never as a value."""
from collections import Counter
import json

import links_of_a_business as links
from lib.business_copy import CannotLook, answers, as_data, computed, literal, quoted
from lib.business_ids import Strangers, ids, ids_in
from lib.business_move_rows import OF_THE_MOVE, STAMPS, printed


def read_back(talk, rows):
    """Reads every row of the business again and compares it with what was to be written. Returns one line for each fault. In every
    field, whatever its name, it looks for another business of this server, for an account of this server, which would seem to have done
    what somebody else did, and for an old sign-in where no list expects one. The copy as it came was asked the first two already
    (strangers in business_move_look.py); this is the second look, at what stands in the tables."""
    rule, rooms, faults = rows.copy.rule, ids(rows.rooms), []
    here_too = Strangers(talk, rows.rooms, rows.accounts.values())
    foreign, stop = here_too.businesses | here_too.accounts, set()
    for table in rule.copied():
        columns = rows.written_columns(table)
        here = rule.condition(table, rooms)
        if table in OF_THE_MOVE:
            here = f"({here}) and {'id' if table == 'business_moves' else 'move_id'} <> {literal(rows.move)}"
        found = Counter()
        for line in talk.lines(f"copy (select {', '.join(map(quoted, columns))} from public.{quoted(table)} where {here}) to stdout;\n"):
            found[printed(line)] += 1
            met = ids_in(line.decode())
            if not met.isdisjoint(rows.old_users) or not met.isdisjoint(foreign):
                for name, text in zip(columns, line.decode().rstrip('\n').split('\t')):
                    held = ids_in(text)
                    stop.update(f'{table}.{name} {said}' for said in here_too.among(held))
                    if not held & rows.old_users or name in STAMPS or f'{table}.{name}' in rule.changes and held & set(rows.accounts.values()):
                        continue
                    if f'{table}.{name}' not in rule.keeps_person:
                        stop.add(f'{table}.{name} holds a sign-in of the old server, and no list says what becomes of it')
        expected = rows.expected.get(table, Counter())
        apart = max(sum((expected - found).values()), sum((found - expected).values()))
        if apart:
            faults.append(f'{table}: {apart} row(s) are not as they were copied')
    for _, table, _, record in rows.waiting:
        stop.update(f'{table}, a row that waits, {said}' for said in here_too.among(ids_in(json.dumps(record))))
    return faults + sorted(stop)


def tied(talk, rule, rooms):
    """Asks of the written rows what out asks before it copies: a business tied to an organisation does not come. A row it shares with
    another business stays on the old server, so none may be here."""
    ties = rule.stops + [[table, condition, f'{table}: a row here ties it to another business'] for table, condition in rule.shared]
    asked = ' union all '.join(f"select {n} as n, {literal(said)} as said where exists (select 1 from public.{quoted(table)} where "
                               f"{condition.replace(':businesses', rooms)})" for n, (table, condition, said) in enumerate(ties))
    return talk.ask(f'select s.said from ({asked}) s order by s.n;')


def without_target(talk, rows, keys, made):
    """Asks each key of the rows: does it lead to a record of the same business, or to a list that the rule allows? [made] are the people
    this move makes."""
    rule, rooms, asked = rows.copy.rule, ids(rows.rooms), []
    copied = set(rule.copied())
    of = lambda table: f'(select * from public.{quoted(table)} where {rule.of_business(table, rooms)})'
    for table, columns, parent, there in keys:
        if table not in copied:
            continue
        # Outside the business a key leads only to a fixed list of the server, to a sign-in that is known, or to a person made by this move.
        kind = rule.parents.get(parent)
        target = (of(parent) if parent in copied else f'public.{quoted(parent)}' if kind == 'reference' else
                  f'(select unnest({ids(rows.accounts.values())}) as id)' if parent == 'auth.users' else
                  f'(select v::uuid as id from jsonb_array_elements_text({as_data(made)}) v)' if parent == 'directory_people' else None)
        same = ' and '.join(f'p.{quoted(b)} = c.{quoted(a)}' for a, b in zip(columns, there))
        filled = ' and '.join(f'c.{quoted(a)} is not null' for a in columns)
        there_is = f' and not exists (select 1 from {target} p where {same})' if target else ''
        asked.append((f"{table} ({', '.join(columns)})", f'select count(*) from {of(table)} c where {filled}{there_is};'))
    text = links.RULE.read_text()
    meant = links.between_businesses(text)
    found = [line.split('|') for line in talk.ask(links.block(text, 'catalogue') + ' order by 1;')]
    asked += [(link, f"select count(*) from public.{quoted(child)} a join public.{quoted(parent)} b on {pairs} "
                     f'where a.workspace_id = any({rooms}) and a.workspace_id <> b.workspace_id;')
              for link, child, parent, pairs in found if link not in meant]
    said = talk.ask('\n'.join(sql for _, sql in asked))
    if len(said) != len(asked) or not found:
        raise CannotLook('the server left a question open')
    return [f'{subject}: {n} row(s) name a record that is not there, or not of this business' for (subject, _), n in zip(asked, said) if int(n)]


def answered(talk, rows):
    """Asks the checks of the app again: the signature of each invoice, the books, what the server computes itself."""
    now = json.loads(talk.ask(answers(ids(rows.rooms), rows.owner, computed(rows.columns)))[0])
    then, faults = rows.copy.manifest['answers'], []
    if now['signatures'] != then['signatures']:
        apart = sum(now['signatures'].get(i) != then['signatures'].get(i) for i in {**now['signatures'], **then['signatures']})
        faults.append(f'invoices: the signature of {apart} is judged otherwise than on the old server')
    if now['books'] != then['books']:
        faults.append(f"the books: {len(now['books'])} point(s) that do not add up, {len(then['books'])} on the old server")
    return faults + [f'{name}: not the values of the old server' for name in sorted(now['computed']) if now['computed'][name] != then['computed'].get(name)]
