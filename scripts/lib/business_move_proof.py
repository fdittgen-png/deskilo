# SPDX-License-Identifier: AGPL-3.0-or-later
"""What is asked before a business that came in is kept: with the triggers off, neither a key nor a rule of the app looked at it.
See scripts/business_move.py for how the steps are called. What is found is said as a table and a number, never as a value."""
from collections import Counter

import links_of_a_business as links
from lib.business_copy import CannotLook, answers, as_data, computed, literal, quoted
from lib.business_move_rows import OF_THE_MOVE, STAMPS, UUID, printed

# The places that keep an old sign-in and say who it was; everywhere else one that has an account here would get its rights.
ONLY_NOTED = tuple(f'{t}.' for t in OF_THE_MOVE)


def ids(values):
    """SQL for a list of ids."""
    return 'array[' + ', '.join(map(literal, values)) + ']::uuid[]'


def read_back(talk, rows, others):
    """Reads every row of the business again and compares it with what was to be written. Returns one line for each fault."""
    rule, rooms, faults, noted = rows.copy.rule, ids(rows.rooms), [], set()
    stop = {}
    for table in rule.copied():
        columns = rows.written_columns(table)
        here = rule.condition(table, rooms)
        if table in OF_THE_MOVE:
            here = f"({here}) and {'id' if table == 'business_moves' else 'move_id'} <> {literal(rows.move)}"
        found = Counter()
        for line in talk.lines(f"copy (select {', '.join(map(quoted, columns))} from public.{quoted(table)} where {here}) to stdout;\n"):
            found[printed(line)] += 1
            met = set(UUID.findall(line.decode()))
            if not met.isdisjoint(rows.old_users) or not met.isdisjoint(others):
                for name, text in zip(columns, line.decode().rstrip('\n').split('\t')):
                    held = set(UUID.findall(text))
                    if held & others:
                        stop[f'{table}.{name} names another business of this server'] = 1
                    if not held & rows.old_users or name in STAMPS or f'{table}.{name}' in rule.changes and rows.owner in held:
                        continue
                    if f'{table}.{name}' not in rule.keeps_person:
                        stop[f'{table}.{name} holds a sign-in of the old server, and no list says what becomes of it'] = 1
                    elif not table in OF_THE_MOVE:
                        noted |= held & rows.old_users
        expected = rows.expected.get(table, Counter())
        apart = max(sum((expected - found).values()), sum((found - expected).values()))
        if apart:
            faults.append(f'{table}: {apart} row(s) are not as they were copied')
    noted.discard(rows.owner)
    if noted and int(talk.ask(f"select count(*) from auth.users u where u.id in (select v::uuid from jsonb_array_elements_text({as_data(sorted(noted))}) v);")[0]):
        stop['a column without a key names a sign-in of this server that is not the owner'] = 1
    return faults + sorted(stop)


def without_target(talk, rows, keys):
    """Asks each key of the rows: does it lead to a record, and to one of the same business?"""
    rule, rooms, asked = rows.copy.rule, ids(rows.rooms), []
    copied = set(rule.copied())
    of = lambda table: f'(select * from public.{quoted(table)} where {rule.of_business(table, rooms)})'
    for table, columns, parent, there in keys:
        if table not in copied:
            continue
        schema, _, name = parent.rpartition('.')
        target = of(parent) if parent in copied else f"{quoted(schema or 'public')}.{quoted(name)}"
        same = ' and '.join(f'p.{quoted(b)} = c.{quoted(a)}' for a, b in zip(columns, there))
        filled = ' and '.join(f'c.{quoted(a)} is not null' for a in columns)
        asked.append((f"{table} ({', '.join(columns)})", f'select count(*) from {of(table)} c where {filled} and not exists (select 1 from {target} p where {same});'))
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
    import json
    now = json.loads(talk.ask(answers(ids(rows.rooms), rows.owner, computed(rows.columns)))[0])
    then, faults = rows.copy.manifest['answers'], []
    if now['signatures'] != then['signatures']:
        apart = sum(now['signatures'].get(i) != then['signatures'].get(i) for i in {**now['signatures'], **then['signatures']})
        faults.append(f'invoices: the signature of {apart} is judged otherwise than on the old server')
    if now['books'] != then['books']:
        faults.append(f"the books: {len(now['books'])} point(s) that do not add up, {len(then['books'])} on the old server")
    return faults + [f'{name}: not the values of the old server' for name in sorted(now['computed']) if now['computed'][name] != then['computed'].get(name)]
