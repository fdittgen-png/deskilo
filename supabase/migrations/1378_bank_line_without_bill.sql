-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one table, one column, one built-in category; four new functions for apps, helpers; the functions that write on a
--  movement patched; bank_line_left_cents, bank_line_is_spread, bank_line_status, bank_line_is_unmapped and
--  bank_statements_v1 restated)
--
-- A movement of the bank is booked as a cost or as an income where it is seen, without a bill or an invoice.
--   book_bank_line_v1 books what is left of a movement: a bank charge of 18.90 as a cost of a category, with the input tax
--   of a rate when one is named; interest received as income. For money in it also books the fee the bank kept before it
--   paid out: the fee is a cost, and the movement can be given to invoices of that much more.
--   unbook_bank_line_v1 takes an entry back by a second row that names the first. Nothing is changed or deleted.
--   A cost the person could not approve alone as a bill is refused (refuse_own_decision); its way is the supplier's bill.
--   The charge of a bank and the fee it kept follow the same limit, its default included.
-- A movement can be marked "to clarify" (set_aside_bank_line_v1, kind to_clarify): it keeps its note and stays open.
-- bank_line_last_time_v1 reads what an earlier movement like an open one ended as. It books nothing.
-- The list of statements (bank_statements_v1) counts what is to do from sums (bank_statement_counts), so three years of
-- movements open like one month. No figure of it changes.
--
-- An app of the last release reads a movement that carries an entry as reconciled or matched. Its undoing meets DKB01, and
-- the ends that would take the whole movement refuse. A movement to clarify is open to it, with every end it knows.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── the built-in category of a bank's charges ───────────────────────────────
-- Gives a business the built-in categories it does not have yet, not where it made one of that name itself.
-- restates 1365
create or replace function public.expense_categories_seed(p_workspace_id uuid)
returns void language sql security definer set search_path = public as $fn$
  insert into public.expense_categories (workspace_id, code, built_in, sort_order, retired_at)
  select p_workspace_id, b.code, true, b.ord, case when b.retired then now() end
    from (values ('coffee', 10, false, '{}'::text[]), ('supplies', 20, false, '{}'), ('equipment', 30, false, '{}'),
                 ('rent', 34, false, '{rent,miete,loyer,alquiler,affitto}'),
                 ('subscriptions', 36, false, '{subscriptions,abonnements,suscripciones,abbonamenti}'),
                 ('bank_charges', 38, false, '{bank charges,bank fees,bankspesen,bankgebühren,frais bancaires,gastos bancarios,comisiones bancarias,spese bancarie,commissioni bancarie}'),
                 ('other', 40, false, '{}'), ('scheduled', 50, true, '{}')) as b (code, ord, retired, names)
   where not exists (select 1 from public.expense_categories c
                      where c.workspace_id = p_workspace_id and lower(btrim(c.label)) = any (b.names))
  on conflict (workspace_id, code) do nothing;
$fn$;
revoke execute on function public.expense_categories_seed(uuid) from public, anon, authenticated;
select public.expense_categories_seed(w.id) from public.workspaces w;

-- ── the entries of a movement ───────────────────────────────────────────────
create table public.bank_line_entries (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  direction text not null check (direction in ('cost', 'income')),
  amount_cents bigint not null check (amount_cents > 0),
  category_id uuid references public.expense_categories(id),
  -- the category's name as it was; empty for an income
  category text not null default '',
  vat_rate_id uuid references public.vat_rates(id) on delete set null,
  vat_percent numeric check (vat_percent > 0),
  net_cents bigint not null,
  tax_cents bigint not null default 0,
  deductible_cents bigint not null default 0,
  entry_day date not null,
  note text not null default '' check (char_length(note) <= 300),
  -- the entry this row takes back, with the reason
  undoes_entry_id uuid,
  reason text not null default '' check (char_length(reason) <= 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  unique (workspace_id, id),
  constraint bank_line_entries_once unique (undoes_entry_id),
  constraint bank_line_entries_request unique (workspace_id, request_id),
  foreign key (workspace_id, undoes_entry_id) references public.bank_line_entries (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check ((direction = 'cost') = (category_id is not null)),
  check (net_cents + tax_cents = amount_cents and deductible_cents between 0 and tax_cents),
  check (direction = 'cost' or tax_cents = 0),
  check ((undoes_entry_id is null) = (reason = ''))
);
select public.ensure_system_columns('bank_line_entries');
select public.ensure_table_guards('public.bank_line_entries', array['viewFinances', 'issueInvoices', 'recordOutgoingPayments'], null);
create index bank_line_entries_line on public.bank_line_entries (line_id);
create index bank_line_entries_day on public.bank_line_entries (workspace_id, entry_day);

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('bank_line_entries', null);
-- END EXPORT TABLE ROWS

-- The entries of the movement [p_line_id] that stand: neither an undoing nor undone. It says that it returns one row, as
-- nearly every movement has none or one.
create or replace function public.bank_line_entries_of(p_line_id uuid)
returns setof public.bank_line_entries language sql stable security definer rows 1 set search_path = public as $fn$
  select e.* from public.bank_line_entries e
   where e.line_id = p_line_id and e.undoes_entry_id is null
     and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id);
$fn$;
revoke execute on function public.bank_line_entries_of(uuid) from public, anon, authenticated;

-- What the entries take of the movement [l]: a cost of money out and an income of money in take their amount. The fee the
-- bank kept of money in gives its amount, for the customers paid that much more than arrived.
create or replace function public.bank_line_booked_cents(l public.bank_statement_lines)
returns bigint language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(case when (e.direction = 'income') = (l.amount_cents > 0) then e.amount_cents else -e.amount_cents end), 0)::bigint
    from public.bank_line_entries_of(l.id) e;
$fn$;
revoke execute on function public.bank_line_booked_cents(public.bank_statement_lines) from public, anon, authenticated;

-- What is left of a movement, in or out: the one figure every reader uses.
-- restates 1377
create or replace function public.bank_line_left_cents(l public.bank_statement_lines)
returns bigint language sql stable security definer set search_path = public as $fn$
  select case when l.amount_cents > 0 then
    -- Money in: less what a supplier paid back with it and less every customer's payment made from it.
    l.amount_cents::bigint - public.bank_line_refunded_cents(l.id)
      - coalesce((select sum(le.amount_cents) from public.bank_line_receipts_of(l) r
                    join public.ledger_entries le on le.id = r.ledger_id), 0) else
    -l.amount_cents::bigint
      - coalesce((select p.amount_cents from public.outgoing_payments p where p.id = l.outgoing_payment_id), 0)
      - coalesce((select sum(b.amount_cents) from public.bank_line_payments b where b.line_id = l.id), 0) end
    - public.bank_line_booked_cents(l);
$fn$;
revoke execute on function public.bank_line_left_cents(public.bank_statement_lines) from public, anon, authenticated;

-- Whether the movement [l] carries nothing yet: no payment out, no refund of a supplier, no entry.
-- restates 1208
create or replace function public.bank_line_is_unmapped(l public.bank_statement_lines)
returns boolean language sql stable security definer set search_path = public as $fn$
  select l.outgoing_payment_id is null and public.bank_line_refunded_cents(l.id) = 0
     and not exists (select 1 from public.bank_line_payments b where b.line_id = l.id)
     and not exists (select 1 from public.bank_line_entries_of(l.id));
$fn$;
revoke execute on function public.bank_line_is_unmapped(public.bank_statement_lines) from public, anon, authenticated;

-- Whether the movement [l] is spread, so what is left is nobody's credit: its first payment is less than the movement, or
-- an entry stands beside it.
-- restates 1377
create or replace function public.bank_line_is_spread(l public.bank_statement_lines)
returns boolean language sql stable security definer set search_path = public as $fn$
  select l.amount_cents > 0 and (exists (
    select 1 from public.ledger_entries le where le.id = l.payment_ledger_id and le.amount_cents < l.amount_cents)
    or exists (select 1 from public.bank_line_entries_of(l.id)));
$fn$;
revoke execute on function public.bank_line_is_spread(public.bank_statement_lines) from public, anon, authenticated;

-- ── Where a line stands: an entry that takes what is left ends it, with the words the apps know.
-- restates 1377
create or replace function public.bank_line_status(l public.bank_statement_lines)
returns text language sql stable security definer set search_path = public as $fn$
  select case
    when l.outgoing_payment_id is not null
      or (l.amount_cents < 0 and exists (select 1 from public.bank_line_entries_of(l.id))) then
      case when public.bank_line_left_cents(l) > 0 then l.state else 'reconciled' end
    -- Money out that paid back a refunded credit note names it.
    when l.amount_cents < 0 and l.invoice_id is not null then 'reconciled'
    when l.amount_cents > 0 and public.bank_line_refunded_cents(l.id) >= l.amount_cents then 'matched'
    -- Money in counts the parts of every customer, and the entries, against the whole movement.
    when l.payment_ledger_id is not null then
      (select case when bool_or(e.status = 'pending') then 'pending'
                   when sum(imp.amount_cents) >= l.amount_cents - public.bank_line_booked_cents(l) then 'matched'
                   else 'recorded' end
         from public.bank_line_receipts_of(l) r
         join public.invoice_match_payments imp on imp.payment_ledger_id = r.ledger_id
         left join public.events e on e.id = imp.event_id)
    when l.amount_cents > 0 and l.state = 'open' and public.bank_line_left_cents(l) <= 0 then 'matched'
    else l.state end;
$fn$;
revoke execute on function public.bank_line_status(public.bank_statement_lines) from public, anon;

-- How many movements each statement of the business [p_workspace_id] holds, and how many of them are still to do: open, to
-- review, or with money left over by the customers it was given to.
-- It says for every movement what bank_line_status and bank_line_left_cents say for one, but reads each kind of record
-- once for all of them: a list of statements counts every movement ever imported. A new way to settle a movement goes into
-- both; the pgTAP file of the statement counts compares them movement by movement.
create or replace function public.bank_statement_counts(p_workspace_id uuid)
returns table (statement_id uuid, lines bigint, open bigint)
language sql stable security definer set search_path = public as $fn$
  with moved as materialized (
    select l.id, l.statement_id, l.amount_cents, l.state, l.payment_ledger_id, l.outgoing_payment_id, l.invoice_id,
           -- set aside, a payout or a duplicate, and no payment on it: its own row says that nothing is to do
           l.payment_ledger_id is not null or l.state in ('open', 'review') as asked
      from public.bank_statements s join public.bank_statement_lines l on l.statement_id = s.id
     where s.workspace_id = p_workspace_id
  ), firsts as (
    -- the payment a movement names itself: one of a customer for money in, one to a supplier or a member for money out
    select m.id, le.amount_cents::bigint as cents from moved m join public.ledger_entries le on le.id = m.payment_ledger_id
     union all
    select m.id, p.amount_cents from moved m join public.outgoing_payments p on p.id = m.outgoing_payment_id
  ), others as (
    -- the payments beside it
    select r.line_id, sum(le.amount_cents)::bigint as cents
      from public.bank_line_receipts r join public.ledger_entries le on le.id = r.payment_ledger_id
     where r.line_id in (select id from moved where asked and amount_cents > 0) group by r.line_id
     union all
    select b.line_id, sum(b.amount_cents)::bigint from public.bank_line_payments b
     where b.line_id in (select id from moved where asked and amount_cents < 0) group by b.line_id
  ), refunds as (
    select r.line_id, sum(r.amount_cents)::bigint as cents from public.purchase_supplier_refunds r
     where r.line_id in (select id from moved where asked and amount_cents > 0) group by r.line_id
  ), booked as (
    -- the entries that stand: an income of money in and a cost of money out take their amount, a fee gives it
    select e.line_id, sum(case when (e.direction = 'income') = (m.amount_cents > 0) then e.amount_cents else -e.amount_cents end)::bigint as cents
      from public.bank_line_entries e join moved m on m.id = e.line_id
     where m.asked and e.undoes_entry_id is null
       and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id) group by e.line_id
  ), summed as (
    select m.*, b.line_id is not null as has_entry, coalesce(r.cents, 0) as refunded,
           abs(m.amount_cents) - coalesce(f.cents, 0) - coalesce(o.cents, 0) - coalesce(r.cents, 0) - coalesce(b.cents, 0) as left_cents
      from moved m
      left join firsts f on f.id = m.id
      left join others o on o.line_id = m.id
      left join refunds r on r.line_id = m.id
      left join booked b on b.line_id = m.id
  )
  select x.statement_id, count(*), count(*) filter (where x.asked and case
           -- given to customers: it is to do as long as money is left over, for that is nobody's credit
           when x.payment_ledger_id is not null then x.left_cents > 0
           when x.outgoing_payment_id is not null or (x.amount_cents < 0 and x.has_entry) then x.left_cents > 0
           -- money out that names a credit note paid it back
           when x.amount_cents < 0 then x.invoice_id is null
           when x.refunded >= x.amount_cents then false
           else x.state = 'review' or x.left_cents > 0 end)
    from summed x group by x.statement_id;
$fn$;
revoke execute on function public.bank_statement_counts(uuid) from public, anon, authenticated;

-- The statements of a business, the newest first, each with its movements and how many are still to do.
-- restates 1377
create or replace function public.bank_statements_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.bank_import_actor(p_workspace_id, 'read');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', s.id, 'format', s.format, 'account', s.account, 'currency', s.currency,
      'statement_ref', s.statement_ref, 'file_name', s.file_name,
      'source_sha256', s.source_sha256,
      'period_from', s.period_from, 'period_to', s.period_to,
      'opening_cents', s.opening_cents, 'closing_cents', s.closing_cents,
      'imported_at', s.imported_at,
      -- A customer's payment without an invoice waits in the list of the invoices, not here.
      'lines', coalesce(c.lines, 0), 'open', coalesce(c.open, 0))
      order by s.period_to desc, s.imported_at desc)
      from public.bank_statements s left join public.bank_statement_counts(p_workspace_id) c on c.statement_id = s.id
     where s.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.bank_statements_v1(uuid) from public, anon;
grant execute on function public.bank_statements_v1(uuid) to authenticated;

-- The name of the member who wrote a record of a movement, empty when none is known.
create or replace function public.bank_line_by_name(p_member_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce((select coalesce(nullif(m.managed_name, ''), (select public.profile_full_name(p) from public.profiles p where p.id = m.user_id))
                     from public.members m where m.id = p_member_id), '');
$fn$;
revoke execute on function public.bank_line_by_name(uuid) from public, anon, authenticated;

-- The entries of the movement [p_line_id] as an app reads them.
create or replace function public.bank_line_entries_json(p_line_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', e.id, 'kind', case when e.direction = 'income' then 'income' when l.amount_cents > 0 then 'fee' else 'cost' end,
           'category_id', e.category_id, 'category_code', c.code, 'category', e.category,
           'amount_cents', e.amount_cents, 'vat_percent', e.vat_percent, 'tax_cents', e.tax_cents,
           'deductible_cents', e.deductible_cents, 'day', e.entry_day, 'note', e.note,
           'by', public.bank_line_by_name(e.actor_member_id)) order by e.created_datetime, e.id), '[]'::jsonb)
    from public.bank_line_entries_of(p_line_id) e
    join public.bank_statement_lines l on l.id = e.line_id
    left join public.expense_categories c on c.id = e.category_id;
$fn$;
revoke execute on function public.bank_line_entries_json(uuid) from public, anon, authenticated;

-- ── Books what is left of a movement, or the fee kept of money in.
create or replace function public.book_bank_line_v1(p_line_id uuid, p_category_id uuid, p_vat_rate_id uuid, p_note text,
  p_request_id uuid, p_fee_cents bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_in bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_digest text;
  v_note text := btrim(coalesce(p_note, ''));
  v_cost boolean;
  v_amount bigint;
  v_costs bigint;
  -- plain variables, not a record: the insert below names them for an income too, which never reads a category
  v_category_id uuid;
  v_category text := '';
  v_vat jsonb;
  v_net bigint;
  v_deductible bigint := 0;
  v_entry uuid;
begin
  -- Authorised first, locked after. The right follows the line: money in is the biller's, money out the payer's.
  select workspace_id, amount_cents into v_ws, v_in from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, case when v_in < 0 then 'recordOutgoingPayments' else 'issueInvoices' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'category_id', p_category_id, 'vat_rate_id', p_vat_rate_id,
                                     'note', v_note, 'fee_cents', p_fee_cents)::text);
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'book_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if char_length(v_note) > 300 then
    raise exception 'a note has at most 300 characters' using errcode = 'DKB02';
  end if;
  if v_line.state in ('review', 'duplicate') then
    raise exception 'this movement is to review, or a duplicate: nothing is booked from it' using errcode = 'DKB02';
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
  if public.bank_line_status(v_line) = 'pending' then
    raise exception 'a match of this movement awaits its validation: decide it there first' using errcode = 'DKB01';
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    raise exception 'this movement carries the refund of a supplier: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    raise exception 'the movement is in another currency than the business' using errcode = 'DKB02';
  end if;

  v_costs := coalesce((select sum(e.amount_cents) from public.bank_line_entries_of(v_line.id) e where e.direction = 'cost'), 0);
  if p_fee_cents is not null then
    if v_line.amount_cents < 0 then
      raise exception 'the bank keeps a fee of money in only' using errcode = 'DKB02';
    end if;
    if p_fee_cents <= 0 or v_costs + p_fee_cents > v_line.amount_cents then
      raise exception 'the fee is more than nothing and at most what the movement brought' using errcode = 'DKB02';
    end if;
    v_cost := true;
    v_amount := p_fee_cents;
  else
    v_cost := v_line.amount_cents < 0;
    v_amount := public.bank_line_left_cents(v_line);
    if v_amount <= 0 or (v_cost and v_line.invoice_id is not null) then
      raise exception 'nothing is left of this movement' using errcode = 'DKB01';
    end if;
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'entry'),
      'this movement is dated inside a closed period of the books');
  end if;

  v_net := v_amount;
  if v_cost then
    select c.category_id, c.snapshot into v_category_id, v_category from public.expense_category_resolve(v_ws, p_category_id, null, null) c;
    if p_vat_rate_id is not null then
      v_vat := public.expense_vat_payload(v_ws, jsonb_build_object('vat_rate_id', p_vat_rate_id));
      select s.net_cents, s.deductible_cents into v_net, v_deductible
        from public.vat_input_split(v_amount, (v_vat ->> 'percent')::numeric, (v_vat ->> 'deductible_pct')::numeric) s;
    end if;
    -- The rule for a bill the person approves alone holds for the costs of the movement together.
    -- Below the limit of the business the right for the movement is enough. The charge of a
    -- bank and the fee it kept are no exception: whoever books chooses the category and the fee.
    if v_costs + v_amount >= public.workspace_limit_minor(v_ws, 'purchase.single_approval_below_units')
       and public.may_decide_own(v_ws, 'approveExpenses', v_me, v_costs + v_amount) is null then
      perform public.refuse_own_decision(v_ws, 'approveExpenses', v_me,
        'another person must approve this cost: the limit in the settings decides from which amount. A bill of the supplier can wait for that approval');
    end if;
  else
    if p_vat_rate_id is not null then
      raise exception 'an income with VAT needs an invoice' using errcode = 'DKB02';
    end if;
    if p_category_id is not null then
      raise exception 'an income names no category of costs' using errcode = 'DKB02';
    end if;
  end if;

  insert into public.bank_line_entries (workspace_id, line_id, direction, amount_cents, category_id, category, vat_rate_id,
    vat_percent, net_cents, tax_cents, deductible_cents, entry_day, note, request_id, actor_member_id)
  values (v_ws, v_line.id, case when v_cost then 'cost' else 'income' end, v_amount, v_category_id, v_category, p_vat_rate_id, (v_vat ->> 'percent')::numeric, v_net, v_amount - v_net,
    v_deductible, v_line.value_date, v_note, p_request_id, v_me)
  returning id into v_entry;
  return public.request_finish(v_ws, p_request_id, 'book_bank_line_v1', v_digest, jsonb_build_object(
    'id', v_line.id, 'entry_id', v_entry, 'entries', public.bank_line_entries_json(v_line.id),
    'left_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line), 'replayed', false));
end;
$fn$;
revoke execute on function public.book_bank_line_v1(uuid, uuid, uuid, text, uuid, bigint) from public, anon;
grant execute on function public.book_bank_line_v1(uuid, uuid, uuid, text, uuid, bigint) to authenticated;

-- ── Takes an entry back by a row that names it, on the entry's own day.
create or replace function public.unbook_bank_line_v1(p_line_id uuid, p_reason text, p_request_id uuid, p_entry_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_in bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_digest text;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_ids uuid[];
  v_entry public.bank_line_entries;
begin
  select workspace_id, amount_cents into v_ws, v_in from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, case when v_in < 0 then 'recordOutgoingPayments' else 'issueInvoices' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'entry_id', p_entry_id, 'reason', v_reason)::text);
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'unbook_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if v_reason = '' then
    raise exception 'state why the entry is undone' using errcode = 'DKB02';
  end if;
  if char_length(v_reason) > 300 then
    raise exception 'the reason is longer than 300 characters' using errcode = 'DKB02';
  end if;
  v_ids := array(select e.id from public.bank_line_entries_of(p_line_id) e where p_entry_id is null or e.id = p_entry_id);
  if cardinality(v_ids) = 0 then
    raise exception 'this movement carries no such entry' using errcode = 'DKB01';
  end if;
  if cardinality(v_ids) > 1 then
    raise exception 'this movement carries several entries: name the one to undo' using errcode = 'DKB02';
  end if;
  select * into v_entry from public.bank_line_entries where id = v_ids[1];
  if v_line.amount_cents > 0 and v_entry.direction = 'cost' and public.bank_line_left_cents(v_line) < v_entry.amount_cents then
    raise exception 'the payments or the income of this movement need this fee: undo one of them first' using errcode = 'DKB04';
  end if;
  if public.book_period_closed(v_ws, v_entry.entry_day) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_entry.entry_day, 'what', 'entry'),
      'this entry is dated inside a closed period of the books');
  end if;
  insert into public.bank_line_entries (workspace_id, line_id, direction, amount_cents, category_id, category, vat_rate_id,
    vat_percent, net_cents, tax_cents, deductible_cents, entry_day, undoes_entry_id, reason, request_id, actor_member_id)
  values (v_ws, v_line.id, v_entry.direction, v_entry.amount_cents, v_entry.category_id, v_entry.category, v_entry.vat_rate_id,
    v_entry.vat_percent, v_entry.net_cents, v_entry.tax_cents, v_entry.deductible_cents, v_entry.entry_day, v_entry.id, v_reason,
    p_request_id, v_me);
  return public.request_finish(v_ws, p_request_id, 'unbook_bank_line_v1', v_digest, jsonb_build_object(
    'id', v_line.id, 'entry_id', v_entry.id, 'entries', public.bank_line_entries_json(v_line.id),
    'left_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line), 'replayed', false));
end;
$fn$;
revoke execute on function public.unbook_bank_line_v1(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.unbook_bank_line_v1(uuid, text, uuid, uuid) to authenticated;

-- ── To clarify: a note on a movement that stays open ────────────────────────
alter table public.bank_line_closures drop constraint bank_line_closures_kind_check;
alter table public.bank_line_closures add constraint bank_line_closures_kind_check
  check (kind in ('bank_fee', 'tax', 'own_transfer', 'private', 'other', 'returned', 'to_clarify'));
-- audience: all row readers (the record that says why an open movement waits, read by whoever reads the line)
alter table public.bank_statement_lines add column clarify_id uuid references public.bank_line_closures(id);

-- What the open movement [l] waits for: the note of "to clarify", its day and who wrote it. Null once the movement ended.
create or replace function public.bank_line_to_clarify(l public.bank_statement_lines)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('note', c.note, 'day', public.book_local_day(c.workspace_id, c.created_datetime),
                            'by', public.bank_line_by_name(c.actor_member_id))
    from public.bank_line_closures c
   where c.id = l.clarify_id and l.state = 'open' and public.bank_line_left_cents(l) > 0;
$fn$;
revoke execute on function public.bank_line_to_clarify(public.bank_statement_lines) from public, anon, authenticated;

-- ── The functions that write on a movement ──────────────────────────────────
do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    -- a movement to clarify stays open; the record is named by the line
    ('public.set_aside_bank_line_v1(uuid, text, text, uuid)', $a$'private', 'other') then$a$, $b$'private', 'other', 'to_clarify') then$b$),
    ('public.set_aside_bank_line_v1(uuid, text, text, uuid)', $a$     set state = 'set_aside', closure_id = v_closure
$a$, $b$     set state = case when p_kind = 'to_clarify' then 'open' else 'set_aside' end,
         closure_id = case when p_kind <> 'to_clarify' then v_closure end,
         clarify_id = case when p_kind = 'to_clarify' then v_closure end
$b$),
    ('public.reopen_bank_line_v1(uuid, text, uuid)', $a$  v_closure := v_line.closure_id;
$a$, $b$  -- An open movement that is to clarify loses its note.
  v_closure := coalesce(v_line.closure_id, case when public.bank_line_status(v_line) = 'open' then v_line.clarify_id end);
$b$),
    ('public.reopen_bank_line_v1(uuid, text, uuid)', $a$payout_id = null, closure_id = null, paired_line_id = null$a$,
     $b$payout_id = null, closure_id = null, clarify_id = null, paired_line_id = null$b$),
    -- a payment that takes the whole movement has no place beside an entry
    ('public.match_bank_line_v1(uuid, uuid, text, text)', $a$  if v_line.amount_cents <= 0 then
$a$, $b$  if v_line.payment_ledger_id is null and exists (select 1 from public.bank_line_entries_of(v_line.id)) then
    raise exception 'this movement carries a cost or an income: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then
$b$),
    ('public.take_bank_line_payment_v1(uuid, uuid, uuid)', $a$  if v_line.amount_cents <= 0 then
$a$, $b$  if exists (select 1 from public.bank_line_entries_of(v_line.id)) then
    raise exception 'this movement carries a cost or an income: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then
$b$),
    ('public.attach_bank_line_payment_v1(uuid, uuid, uuid)', $a$  if v_line.amount_cents <= 0 then
$a$, $b$  if exists (select 1 from public.bank_line_entries_of(v_line.id)) then
    raise exception 'this movement carries a cost or an income: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then
$b$),
    ('public.match_bank_line_supplier_credit_v1(uuid, uuid, uuid)', $a$  if v_line.state <> 'open' or public.bank_line_status(v_line) <> 'open' then
$a$, $b$  if v_line.state <> 'open' or public.bank_line_status(v_line) <> 'open'
     or exists (select 1 from public.bank_line_entries_of(v_line.id)) then
$b$),
    ('public.bank_line_returnable(bank_statement_lines)', $a$ and l.closure_id is null;$a$,
     $b$ and l.closure_id is null
     and not exists (select 1 from public.bank_line_entries_of(l.id));$b$),
    -- with an entry each customer's payment is exactly that customer's parts
    ('public.allocate_bank_line_v1(uuid, jsonb, text, uuid)', $a$  if v_ledger is null and (select count(distinct i.member_id)$a$,
     $b$  if v_ledger is null and not public.bank_line_is_spread(v_line) and (select count(distinct i.member_id)$b$),
    ('public.allocate_bank_line_v1(uuid, jsonb, text, uuid)', $a$  if v_line.state in ('review', 'duplicate') then
$a$, $b$  if v_line.payment_ledger_id is null and v_line.amount_cents > 0 and v_line.state = 'open'
     and public.bank_line_left_cents(v_line) <= 0 then
    raise exception 'this movement is booked as an income: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.state in ('review', 'duplicate') then
$b$),
    -- The payment a customer declared stays that customer's, also on a movement spread by an entry: it is detached, never
    -- taken back. It is not detached while another customer's payment stands beside it, for that one would be left without
    -- a first payment. The entry itself stays: it says what the bank kept of the money, whoever paid it.
    ('public.bank_line_take_back_idle(uuid, uuid, uuid, uuid[], text, uuid)',
     $a$       and not exists (select 1 from public.invoice_match_payments p where p.payment_ledger_id = r.ledger_id)
$a$, $b$       and not exists (select 1 from public.invoice_match_payments p where p.payment_ledger_id = r.ledger_id)
       and not exists (select 1 from public.bank_line_links k
                        where k.line_id = l.id and k.kind = 'declared' and k.payment_ledger_id = r.ledger_id
                          and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id))
$b$),
    ('public.bank_line_unlink(uuid, uuid, uuid, text, text, uuid)', $a$    raise exception 'this movement is attached to nothing' using errcode = 'DKB01';
  end if;
$a$, $b$    raise exception 'this movement is attached to nothing' using errcode = 'DKB01';
  end if;
  if p_kind = 'declared' and exists (select 1 from public.bank_line_receipts r where r.line_id = p_line_id) then
    raise exception 'another customer''s payment stands beside this one: undo that first' using errcode = 'DKB04';
  end if;
$b$),
    -- the bank figures: what is left counts for at most what the movement brought
    ('public.kpi_bank_movements(uuid, text, text)', $a$public.bank_line_left_cents(l) as left_cents$a$,
     $b$least(public.bank_line_left_cents(l), abs(l.amount_cents)) as left_cents$b$),
    ('public.bank_statement_lines_v1(uuid)', $a$      'status', public.bank_line_status(l),
$a$, $b$      'status', public.bank_line_status(l),
      -- the costs and the income booked from the movement, and why an open one waits
      'entries', public.bank_line_entries_json(l.id),
      'to_clarify', public.bank_line_to_clarify(l),
$b$)) x(fn, old_text, new_text)
  loop
    v := pg_temp.anchor_replace(pg_get_functiondef(k.fn::regprocedure), k.old_text, k.new_text);
    if v is null then raise exception '% is not as expected: %', k.fn, left(k.old_text, 60) using errcode = 'P0001'; end if;
    execute v;
  end loop;
end
$patch$;

-- ── The books, the return of the input tax ───────────────────────────────────
-- An income without an invoice has an account of its own where the book maps the role other_income.
alter table public.book_mappings drop constraint book_mappings_role_check;
alter table public.book_mappings add constraint book_mappings_role_check check (role ~
  '^(customers|suppliers|revenue|revenue_goods|other_income|bank|vat_output|vat_input|vat_pending|expenses|purchases_goods|write_off|cash_discount|clearing|fees|fixed_assets|stock|prepayments|deposits)(:[A-Za-z0-9_.-]{1,40})?$');
do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    ('public.book_role_account_type(text)', $a$      when 'revenue_goods' then 'income'
$a$, $b$      when 'revenue_goods' then 'income'
      when 'other_income' then 'income'
$b$),
    -- Cost: the cost and its deductible tax against the bank. Income: the bank against the income. A row that takes an
    -- entry back posts the reverse on the entry's day.
    ('public.compute_postings(uuid, uuid, date, date)', $a$    -- ── the tax of bought services released as the bill is settled ──────
$a$, $b$    -- ── a cost or an income booked from a movement, and its taking-back ──
    for pay in
      select e.id, e.direction, e.entry_day as paid_on, e.net_cents, e.deductible_cents, bl.currency, bl.reference, c.code,
             -- without a reference of the bank the start of the entry's id, the same for the row that takes it back
             coalesce(nullif(bl.reference, ''), left(coalesce(e.undoes_entry_id, e.id)::text, 8)) as number,
             case when e.undoes_entry_id is null then e.amount_cents else -e.amount_cents end as amount,
             case when e.undoes_entry_id is null then e.deductible_cents else -e.deductible_cents end as vat,
             case when e.deductible_cents > 0 then
               nullif(public.posting_rate_group(v_country, e.vat_percent, 'S', e.entry_day), '') end as grp
        from public.bank_line_entries e
        join public.bank_statement_lines bl on bl.id = e.line_id
        left join public.expense_categories c on c.id = e.category_id
       where e.workspace_id = p_workspace_id and e.entry_day between p_from and p_to
       order by e.entry_day, e.created_datetime, e.undoes_entry_id is not null, e.id
    loop
      if pay.direction = 'income' then
        v_lines := public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, true)
          || public.posting_line(p_issuer_site_id,
               public.posting_goods_role(p_issuer_site_id, 'other_income', 'revenue', null, pay.paid_on), null, pay.paid_on, pay.amount, false);
      else
        -- bank charges have the account of the fees of the bank where the book maps it
        v_lines := case when pay.code = 'bank_charges'
              and public.posting_goods_role(p_issuer_site_id, 'fees', 'expenses', 'bank', pay.paid_on) = 'fees'
            then public.posting_line(p_issuer_site_id, 'fees', 'bank', pay.paid_on, pay.amount - pay.vat, true)
            else public.posting_line(p_issuer_site_id, 'expenses', null, pay.paid_on, pay.amount - pay.vat, true) end
          || public.posting_line(p_issuer_site_id, 'vat_input', pay.grp, pay.paid_on, pay.vat, true)
          || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false);
      end if;
      v_postings := array_append(v_postings, (public.posting_entry('bank', case when pay.direction = 'income' then 'bank_income' else 'bank_cost' end,
        pay.paid_on, pay.id, pay.number, pay.currency, v_lines) -> 0)
        || jsonb_build_object('value_date', pay.paid_on)
        || case when pay.reference <> '' then jsonb_build_object('bank_reference', pay.reference) else '{}'::jsonb end);
    end loop;

    -- ── the tax of bought services released as the bill is settled ──────
$b$),
    ('public.vat_input_amounts(uuid, date, date)', $a$  union all
  -- The approved bills and credit notes of suppliers$a$, $b$  union all
  -- The costs booked from the bank with a rate, on the bank's day; one taken back counts to zero.
  -- expense_id is the id of the entry here.
  select b.id, b.entry_day, trim_scale(b.vat_percent), 'S',
         case when b.undoes_entry_id is null then 1 else -1 end * (b.net_cents + b.deductible_cents),
         case when b.undoes_entry_id is null then 1 else -1 end * b.net_cents
    from public.bank_line_entries b
   where b.workspace_id = p_workspace_id and b.tax_cents > 0 and b.entry_day between p_start and p_end
     and public.feature_effective(p_workspace_id, 'inputVat')
  union all
  -- The approved bills and credit notes of suppliers$b$)) x(fn, old_text, new_text)
  loop
    v := pg_temp.anchor_replace(pg_get_functiondef(k.fn::regprocedure), k.old_text, k.new_text);
    if v is null then raise exception '% is not as expected: %', k.fn, left(k.old_text, 60) using errcode = 'P0001'; end if;
    execute v;
  end loop;
end
$patch$;

-- The suggested charts name an account for such income.
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('account_map', 'CH', 'coa/26-other_income', '1900-01-01', '{"format":"coa","role":"other_income","account":"6950","label":"Finanzertrag"}'::jsonb, 'KMU-Kontenrahmen 6950 Finanzertrag: the suggested chart names an account for income without an invoice, such as interest; not yet confirmed by an accountant', false),
('account_map', 'DE', 'coa/26-other_income', '1900-01-01', '{"format":"coa","role":"other_income","account":"2650","label":"Sonstige Zinsen und ähnliche Erträge"}'::jsonb, 'DATEV SKR03 2650 Sonstige Zinsen und ähnliche Erträge: the suggested chart names an account for income without an invoice, such as interest; not yet confirmed by an accountant', false),
('account_map', 'ES', 'coa/06-other_income', '1900-01-01', '{"format":"coa","role":"other_income","account":"769","label":"Otros ingresos financieros"}'::jsonb, 'PGC 769 Otros ingresos financieros: the suggested chart names an account for income without an invoice, such as interest; not yet confirmed by an accountant', false),
('account_map', 'FR', 'coa/26-other_income', '1900-01-01', '{"format":"coa","role":"other_income","account":"768000","label":"Autres produits financiers"}'::jsonb, 'PCG 768 Autres produits financiers: the suggested chart names an account for income without an invoice, such as interest; not yet confirmed by an accountant', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- ── The cost figures ────────────────────────────────────────────────────────
-- What the costs booked from the bank come to between two days, one row per entry that stands: the net plus the tax that
-- does not come back, on the entry's day. One taken back has its undoing on the same day, so both are left out.
create or replace function public.bank_line_costs(p_workspace_id uuid, p_from date, p_to date)
returns table (entry_id uuid, line_id uuid, dated date, category text, currency text, note text, cost bigint)
language sql stable security definer set search_path = public as $fn$
  select e.id, e.line_id, e.entry_day, e.category, l.currency, e.note, e.net_cents + e.tax_cents - e.deductible_cents
    from public.bank_line_entries e join public.bank_statement_lines l on l.id = e.line_id
   where e.workspace_id = p_workspace_id and e.direction = 'cost' and e.undoes_entry_id is null
     and e.entry_day between p_from and p_to
     and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id);
$fn$;
revoke execute on function public.bank_line_costs(uuid, date, date) from public, anon, authenticated;

do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    ('public.kpi_costs_summary(uuid, text, text)', $a$       and coalesce(d.original_date, d.received_on) between v_start and v_cut
  )
$a$, $b$       and coalesce(d.original_date, d.received_on) between v_start and v_cut
    union all
    -- a cost booked from a movement of the bank
    select b.entry_id, 'operating', b.currency, 1, b.cost, false from public.bank_line_costs(p_workspace_id, v_start, v_cut) b
  )
$b$),
    -- a category rule spreads it like the line of a bill of that category; it names no place of its own
    ('public.cost_allocation_line_shares(uuid, date, date)', $a$       and coalesce(d.original_date, d.received_on) between p_start and p_cut
$a$, $b$       and coalesce(d.original_date, d.received_on) between p_start and p_cut
    union all
    select b.entry_id, null, b.category, b.currency, b.dated, null, null, null, b.cost
      from public.bank_line_costs(p_workspace_id, p_start, p_cut) b
$b$),
    -- An app of the last release needs a purchase, a line number and a text: the entry stands for the first two.
    ('public.kpi_cost_allocation_lines(uuid, text, text, text, uuid)', $a$'purchase_id', n.purchase_id, 'line_no', l.line_no,
             'description', l.description,$a$, $b$'purchase_id', coalesce(n.purchase_id, n.line_id), 'line_no', coalesce(l.line_no, 1),
             'description', coalesce(l.description, nullif(e.note, ''), e.category), 'bank_line_id', e.line_id,$b$),
    ('public.kpi_cost_allocation_lines(uuid, text, text, text, uuid)', $a$    join public.purchase_lines l on l.id = n.line_id
    join public.purchase_documents d on d.id = n.purchase_id;$a$, $b$    left join public.purchase_lines l on l.id = n.line_id
    left join public.purchase_documents d on d.id = n.purchase_id
    left join public.bank_line_entries e on e.id = n.line_id and n.purchase_id is null;$b$)) x(fn, old_text, new_text)
  loop
    v := pg_temp.anchor_replace(pg_get_functiondef(k.fn::regprocedure), k.old_text, k.new_text);
    if v is null then raise exception '% is not as expected: %', k.fn, left(k.old_text, 60) using errcode = 'P0001'; end if;
    execute v;
  end loop;
end
$patch$;

-- ── As last time ────────────────────────────────────────────────────────────
-- What the text of a movement says without its digits and dates: "Fee 10/2026 no. 4711" and "Fee 11/2026 no. 4720" are
-- the same. Empty when fewer than four letters remain, for that says nothing.
create or replace function public.bank_line_text_key(p_text text)
returns text language sql immutable set search_path = public as $fn$
  select case when char_length(replace(x.k, ' ', '')) >= 4 then x.k else '' end
    from (select btrim(regexp_replace(lower(coalesce(p_text, '')), '[^[:alpha:]]+', ' ', 'g')) as k) x;
$fn$;
revoke execute on function public.bank_line_text_key(text) from public, anon, authenticated;

-- For each open movement of a statement, what the newest movement like it ended as: the same direction and the same
-- account of the other side, else the same text. It is read, never booked.
create or replace function public.bank_line_last_time_v1(p_statement_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_ws uuid;
begin
  select workspace_id into v_ws from public.bank_statements where id = p_statement_id;
  perform public.bank_import_actor(v_ws, 'read');
  return coalesce((
    with ended as materialized (
      select l.id, l.amount_cents > 0 as money_in, l.counterparty_iban as iban, l.value_date,
             public.bank_line_text_key(concat_ws(' ', l.counterparty_name, l.remittance)) as key,
             e.direction as ended_as, null::text as kind, e.category_id, e.category, e.created_datetime as at
        from public.bank_line_entries e join public.bank_statement_lines l on l.id = e.line_id
       where e.workspace_id = v_ws and e.undoes_entry_id is null and (e.direction = 'income') = (l.amount_cents > 0)
         and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id)
      union all
      select l.id, l.amount_cents > 0, l.counterparty_iban, l.value_date,
             public.bank_line_text_key(concat_ws(' ', l.counterparty_name, l.remittance)),
             'set_aside', c.kind, null, '', c.created_datetime
        from public.bank_statement_lines l join public.bank_line_closures c on c.id = l.closure_id
       where l.workspace_id = v_ws and l.state = 'set_aside' and c.kind <> 'returned'
    ), todo as materialized (
      select l.id, l.position, l.amount_cents > 0 as money_in, l.counterparty_iban as iban,
             public.bank_line_text_key(concat_ws(' ', l.counterparty_name, l.remittance)) as key
        from public.bank_statement_lines l
       where l.statement_id = p_statement_id and l.state = 'open' and public.bank_line_status(l) = 'open'
         and public.bank_line_is_unmapped(l)
    )
    select jsonb_agg(jsonb_build_object('line_id', t.id, 'ended_as', b.ended_as, 'set_aside_kind', b.kind,
                       -- a category that was retired since is named and not proposed
                       'category_id', case when c.retired_at is null then b.category_id end, 'category_code', c.code,
                       'category', b.category, 'reason', b.reason, 'day', b.value_date, 'from_line_id', b.id) order by t.position)
      from todo t
      cross join lateral (
        select e.*, case when t.iban <> '' and e.iban = t.iban then 'iban' else 'text' end as reason from ended e
         where e.money_in = t.money_in and ((t.iban <> '' and e.iban = t.iban) or (t.key <> '' and e.key = t.key))
         order by (t.iban <> '' and e.iban = t.iban) desc, e.value_date desc, e.at desc, e.id limit 1) b
      left join public.expense_categories c on c.id = b.category_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.bank_line_last_time_v1(uuid) from public, anon;
grant execute on function public.bank_line_last_time_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1378);
