# SPDX-License-Identifier: AGPL-3.0-or-later
"""The sheet for the owner of a business that moves: one page from the old server, one from the new, with the same figures in the same places.
See scripts/business_move.py for how the steps are called.

Both servers are asked the same question. out keeps the answer in the manifest, in compares its own with it: a figure that differs is
marked and stops the move. The sheet holds counts, sums and the last numbers, no name of a person.
"""
import contextlib
import json
import os
import time

from lib.business_copy import CannotLook, literal, plain, quoted
from lib.business_move_files import in_database
from lib.business_move_rows import OF_THE_MOVE
from lib.business_move_words import words

OLD, NEW = 'owner-sheet-old-server.txt', 'owner-sheet-new-server.txt'
PAYMENT = "kind = 'credit' and category = 'payment'"
# What an owner can count in the app: the rows of one or a few tables, not every table behind them. All others are the rest.
AREAS = {
    'people': [('members', 'true')],
    'bookings': [('reservations', 'true'), ('session_bookings', 'true')],
    'invoices': [('invoices', 'true')],
    'payments': [('ledger_entries', PAYMENT), ('counter_tenders', 'true'), ('outgoing_payments', 'true')],
    'goods': [('services', 'true')],
    'books': [('ledger_entries', f'({PAYMENT}) is not true')],
}
COUNTS = [*AREAS, 'files', 'rest']
MONEY = ['books', 'stock', 'open', 'refund']
JOURNALS = ['invoice', 'credit_note', 'payment', 'quote', 'order', 'purchase_order', 'receipt', 'day_close', 'vat_declaration']


def counted(rule, columns):
    """The tables of which both servers have the same rows. Not those with a person a row cannot be without, because such rows wait on the
    new server; not the addresses made there for members without a sign-in; not what a move notes of itself."""
    waits = {name.split('.')[0] for name, how in rule.changes.items()
             if how == 'person' and columns.get(name.split('.')[0], {}).get(name.split('.')[1], [None, False])[1]}
    return sorted(t for t, decision in rule.tables.items() if decision == 'travels' and t not in waits | {'managed_identities', *OF_THE_MOVE})


def of_room(rule, tables, room, at):
    """SQL for the figures of one [room]. The value of the stock is worked out as the app does it (stock_valuation_v1), but that function
    asks for a signed-in person who may see costs, and a business may have none; the check on two databases compares the two."""
    one = literal(room)
    in_area = {t for of in AREAS.values() for t, _ in of}
    asked = [(area, t, more) for area, of in AREAS.items() for t, more in of] + [('rest', t, 'true') for t in tables if t not in in_area]
    counts = ' union all '.join(f"select {literal(area)}, count(*) from public.{quoted(t)} where ({rule.condition(t, f'array[{one}]::uuid[]')}) and ({more})"
                                for area, t, more in asked)
    return f"""(with goods as (
    select q.quantity, l.cost_state, q.item_id, q.variant_id, l.total_cost_minor - public.stock_lot_vat_after(l.id, {literal(at)}) as cost, l.quantity_received
      from (select m.item_id, m.variant_id, m.lot_id, sum(case when kt.virtual then 0 else m.quantity end) - sum(case when kf.virtual then 0 else m.quantity end) as quantity
              from public.stock_movements m
              join public.stock_locations lf on lf.id = m.from_location_id join public.stock_location_kinds kf on kf.key = lf.kind
              join public.stock_locations lt on lt.id = m.to_location_id join public.stock_location_kinds kt on kt.key = lt.kind
             where m.workspace_id = {one} and m.occurred_at <= {literal(at)} group by 1, 2, 3) q
      left join public.stock_lots l on l.id = q.lot_id and l.workspace_id = {one}
  ), due as materialized (
    select r.currency, coalesce(sum(r.still_due_cents) filter (where r.bucket <> 'refund_due'), 0) + coalesce(sum(r.awaiting_cents), 0) as open,
           sum(r.still_due_cents) filter (where r.bucket = 'refund_due') as refund
      from public.business_receivable_rows({one}) r group by r.currency
  ), money(kind, currency, amount) as (
    select 'books', w.currency_code, sum(case l.kind when 'charge' then l.amount_cents else -l.amount_cents end)
      from public.ledger_entries l join public.workspaces w on w.id = l.workspace_id where l.workspace_id = {one} group by 2
    union all select 'stock', (select currency_code from public.workspaces where id = {one}),
           coalesce(sum(round(g.quantity * g.cost / g.quantity_received)) filter (where g.quantity <> 0 and g.cost_state = 'known'), 0) from goods g having count(*) > 0
    union all select 'open', i.currency, coalesce(d.open, 0)
      from (select distinct currency from public.invoices where workspace_id = {one}) i left join due d on d.currency = i.currency
    union all select 'refund', d.currency, d.refund from due d where d.refund > 0
  )
  select jsonb_build_object('name', w.name, 'language', left(coalesce(w.default_locale, ''), 2), 'environment', w.environment,
    'counts', (select coalesce(jsonb_object_agg(c.area, c.n), '{{}}') from (
       select a.area, sum(a.n)::bigint as n from ({counts}) a(area, n) group by a.area having sum(a.n) > 0) c),
    'uncosted', (select count(distinct (g.item_id, g.variant_id)) from goods g where g.quantity <> 0 and g.cost_state is distinct from 'known'),
    'money', (select jsonb_object_agg(k.kind, (select coalesce(jsonb_object_agg(m.currency, m.amount::bigint), '{{}}') from money m where m.kind = k.kind))
                from unnest(array[{', '.join(map(literal, MONEY))}]) k(kind)),
    -- A currency that has left the list of the server is printed with two decimals, as nearly all are.
    'digits', (select coalesce(jsonb_object_agg(m.currency, coalesce(c.minor_digits, 2)), '{{}}')
                 from (select distinct currency from money) m left join public.currency_reference c on c.code = m.currency),
    -- The number is written with the period it was given in. Where the row does not say that period, the bare number stands there.
    'numbers', (select coalesce(jsonb_object_agg(s.journal, case
         when s.date_part = 'none' then public.number_sequence_format(s.workspace_id, s, s.next_value - 1)
         when s.period_key ~ '^[0-9]{{4}}-[0-9]{{2}}$' or s.date_part = 'year' and s.period_key ~ '^[0-9]{{4}}$'
           then public.number_sequence_format(s.workspace_id, s, s.next_value - 1, (left(s.period_key || '-07', 7) || '-15 12:00+00')::timestamptz)
         else (s.next_value - 1)::text end), '{{}}')
       from public.number_sequences s where s.workspace_id = w.id and s.journal <> 'member' and s.next_value > 1))
    from public.workspaces w where w.id = {one})"""


def question(rule, columns, rooms, at):
    """SQL for the figures of the [rooms] as one line of JSON, the same on both servers. [at] is the moment for which the stock is valued:
    that of the copy on both, or a movement dated ahead would make two values."""
    tables = counted(rule, columns)
    each = ', '.join(f'{literal(room)}, {of_room(rule, tables, room, at)}' for room in rooms)
    return f"select jsonb_build_object('at', {literal(at)}, 'rooms', jsonb_build_object({each}))::text;"


def printable(figures):
    """The [figures] with every text of them fit for one line."""
    for one in figures['rooms'].values():
        one.update({k: plain(one[k]) for k in ('name', 'language')}, numbers={k: plain(v) for k, v in one['numbers'].items()})
    return figures


def files_of(manifest, room, live):
    """The files of the [room] in the copy. None: the business has files and the copy was made without them, which the live room says."""
    if manifest['files'] is None:
        return None if live and sum(manifest['files_not_here'].values()) else []
    return [f for f in manifest['files'] if f['path'].split('/')[0].strip('{}').replace('-', '').lower() == room.replace('-', '')]


def in_order(figures):
    """The ids of the rooms, the live one first."""
    return sorted(figures['rooms'], key=lambda r: (figures['rooms'][r]['environment'] != 'prod', r))


def number(n, digits, say):
    """[n] smallest units with [digits] decimals, in the way of the language."""
    whole, part = divmod(abs(n), 10 ** digits)
    return ('-' if n < 0 else '') + f'{whole:,}'.replace(',', say['thousands']) + (f"{say['decimals']}{part:0{digits}}" if digits else '')


def lines_of(one, files, say):
    """The lines of one room: heading, what it is for the operator, what it is for the owner, value, currency. Nothing is said of nothing."""
    held = {**one['counts'], 'files': say['missing'] if files is None else files}
    found = [('counts', k, say[k], v if type(v) is str else number(v, 0, say), '') for k in COUNTS if (v := held.get(k))]
    for kind in MONEY:
        found += [('money', f'{kind} {c}', say[f'money.{kind}'], number(n, one['digits'].get(c, 2), say), c) for c, n in sorted(one['money'][kind].items())]
        if kind == 'stock' and one['uncosted']:
            found.append(('money', 'goods without cost', say['uncosted'], number(one['uncosted'], 0, say), ''))
    kinds = [*(j for j in JOURNALS if j in one['numbers']), *sorted(set(one['numbers']) - set(JOURNALS))]
    return found + [('numbers', f'number of {j}', say.get(j, j) if j in JOURNALS else j, one['numbers'][j], '') for j in kinds]


def beside(now, then):
    """Each line of [now] with that of [then], None where a side has none, in the order of the sheet."""
    held, before = {l[:2]: l for l in now}, {l[:2]: l for l in then}
    order = ['counts', 'money', 'numbers']
    kinds = {'counts': COUNTS, 'money': MONEY, 'numbers': [f'number of {j}' for j in JOURNALS]}

    def place(key):
        """Where a line stands, whether one server has it or both."""
        first = {'goods without cost': 'stock ~'}.get(key[1], key[1])
        first, name = (first.split(' ')[0], first) if key[0] == 'money' else (first, first)
        known = kinds[key[0]]
        return order.index(key[0]), known.index(first) if first in known else len(known), name
    return [(held.get(key), before.get(key)) for key in sorted({**held, **before}, key=place)]


def page(figures, files, head, before=None, files_before=None):
    """The sheet as text, and what differs from the figures of [before], in the operator's words. [head] is server, day, print and kind."""
    rooms, apart, rows = in_order(figures), [], []
    say = words(figures['rooms'][rooms[0]]['language'])
    for n, room in enumerate(rooms):
        now = lines_of(figures['rooms'][room], files[room], say)
        then = lines_of(before['rooms'][room], files_before[room], say) if before else now
        rows.append(('title', say['test_room']) if n else None)
        heading = None
        for one, other in beside(now, then):
            section, key, label, *_ = one or other
            if section != heading:
                heading = section
                rows.append(('title', say[section]))
            differs = (one and one[3:]) != (other and other[3:])
            if differs:
                apart.append(key)
            rows.append(('line', differs, label, one[3] if one else '-', one[4] if one else '', (f'{other[3]} {other[4]}'.strip() if other else '-')))
    lines = [r for r in rows if r and r[0] == 'line']
    wide, far = max([len(r[2]) for r in lines] + [12]), max([len(r[3]) for r in lines] + [12])
    name, (server, which, day, copy, kind) = figures['rooms'][rooms[0]]['name'], head
    text = [name, '=' * max(len(name), 3), '', *(f'  {label:<{wide}}  {value}' for label, value in (
        (say['server'], f'{say[which]}, {server[:8]}'), (say['day'], day), (say['copy'], f'{copy[:8]}, {say[kind]}')))]
    for r in filter(None, rows):
        if r[0] == 'title':
            text += ['', r[1]]
        else:
            _, differs, label, value, unit, was = r
            text.append((f"{'! ' if differs else '  '}{label:<{wide}}  {value:>{far}} {unit}".rstrip()) + (f"   {say['old']}: {was}" if differs else ''))
    if apart:
        text += ['', f"{len(apart)} {say['differ']}"]
    return '\n'.join([*text, '', say['note'], '']), apart


def of_out(manifest, print_of_copy):
    """The sheet of the old server, from the figures that go into the [manifest]."""
    figures = manifest['figures']
    head = manifest['server'], 'old', manifest['made_at'][:10], print_of_copy, 'last' if manifest['move'] else 'trial'
    return page(figures, how_many(manifest, figures, len), head)[0]


def how_many(manifest, figures, count):
    """The number of files of each room, counted by [count]; None where the copy was made without them."""
    held = {room: files_of(manifest, room, n == 0) for n, room in enumerate(in_order(figures))}
    return {room: files if files is None else count(files) for room, files in held.items()}


def of_in(talk, copy, there, print_of_copy):
    """The sheet of the new server, read from its tables in the session [talk], and what on it differs from the old one."""
    manifest = copy.manifest
    before = manifest['figures']
    now = printable(json.loads(talk.ask(question(copy.rule, there['columns'], manifest['businesses'], before['at']))[0]))
    head = there['server'], 'new', time.strftime('%Y-%m-%d', time.gmtime()), print_of_copy, 'last' if manifest['move'] else 'trial'
    files = how_many(manifest, before, lambda held: in_database(talk, held))
    return page(now, files, head, before, how_many(manifest, before, len))


def save(folder, name, text):
    """Writes the sheet for its owner only and returns its path. The folder came from somebody else: the file is made anew and takes the
    place of what has its name, so a link there leads nowhere."""
    target, made = folder / name, folder / f'.{name}.{os.getpid()}'
    try:
        with open(os.open(made, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'w', encoding='utf-8') as file:
            file.write(text)
        os.replace(made, target)
    except OSError:
        raise CannotLook(f'the sheet for the owner could not be written into {folder}: make that possible and call it again') from None
    finally:
        with contextlib.suppress(OSError):
            os.unlink(made)
    return target
