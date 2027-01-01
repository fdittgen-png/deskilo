-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (six keys more in what a movement answers; an app of the last release does not read them and shows a movement explained
-- this way as matched)
--
-- What an online payment service pays out explains itself. The customers paid on the service's page, each payment was
-- recorded by hand on its day, and days later the service pays them out together, less the fee it kept. The movement is
-- matched with those payments; the difference is booked as the fee in the same step, or is the part of a bill of the
-- service that is in the books already. The payments stay as they were recorded and the books gain the fee alone.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('bank.payout_fee_percent', 'int', '10'::jsonb, 1, 50, 'percent', 'billing', array['platform', 'workspace'], 'workspaceSettings', null, true, null, 'decided 1 Jan 2027: ten percent, a small payment carries the fixed part of a fee too', 'Up to which share of the payments a payout is proposed for them, less the fee the payment service kept.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── what was matched ──────────────────────────────────────────────────────────────────────────────────────────────
-- What a payout holds: one row for each payment recorded by hand, whole; and below zero the part of a bill in which the
-- service's fee is in the books already. Taking back is a second row with the opposite amount.
create table public.bank_line_recorded_parts (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null,
  payment_ledger_id uuid,
  fee_purchase_id uuid,
  amount_cents bigint not null check (amount_cents <> 0),
  -- the fee booked in the same step, taken back with it
  fee_entry_id uuid,
  original_part_id uuid,
  reason text not null default '' check (char_length(reason) <= 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  unique (workspace_id, id),
  constraint bank_line_recorded_parts_once unique (original_part_id),
  foreign key (workspace_id, line_id) references public.bank_statement_lines (workspace_id, id) on delete cascade,
  foreign key (workspace_id, payment_ledger_id) references public.ledger_entries (workspace_id, id),
  foreign key (workspace_id, fee_purchase_id) references public.purchase_documents (workspace_id, id),
  foreign key (workspace_id, fee_entry_id) references public.bank_line_entries (workspace_id, id),
  foreign key (workspace_id, original_part_id) references public.bank_line_recorded_parts (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check (num_nonnulls(payment_ledger_id, fee_purchase_id) = 1),
  check ((original_part_id is null) = (reason = '')),
  check ((amount_cents > 0) = ((payment_ledger_id is not null) = (original_part_id is null)))
);
select public.ensure_system_columns('bank_line_recorded_parts');
select public.ensure_table_guards('public.bank_line_recorded_parts', array['viewFinances', 'issueInvoices', 'recordOutgoingPayments'], null);
create index bank_line_recorded_parts_line on public.bank_line_recorded_parts (line_id);
create index bank_line_recorded_parts_payment on public.bank_line_recorded_parts (payment_ledger_id) where payment_ledger_id is not null;
create index bank_line_recorded_parts_fee on public.bank_line_recorded_parts (fee_purchase_id) where fee_purchase_id is not null;
create function public.bank_recorded_part_never_edited() returns trigger
language plpgsql security definer set search_path to 'public'
as $$
begin
  raise exception 'what a payout holds is never edited, it is taken back' using errcode = 'DKD01';
end;
$$;
create trigger bank_line_recorded_parts_kept before update on public.bank_line_recorded_parts
  for each row execute function public.bank_recorded_part_never_edited();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('bank_line_recorded_parts', null);
-- END EXPORT TABLE ROWS

-- ── what a payout can hold ────────────────────────────────────────────────────────────────────────────────────────
-- Whether a payout of the bank holds a payment: then no other movement is that payment.
create function public.payment_in_payout(p_payment_ledger_id uuid) returns boolean
language sql stable security definer set search_path to 'public'
as $$
  select exists (select 1 from public.bank_line_recorded_parts r
                  where r.payment_ledger_id = p_payment_ledger_id and r.original_part_id is null
                    and not exists (select 1 from public.bank_line_recorded_parts b where b.original_part_id = r.id));
$$;

-- The payments recorded by hand from p_from to p_to that no movement brought yet, the oldest first. Cash never comes from a
-- service, and the payouts of a connected one name their payments themselves.
create function public.recorded_payments_open(p_workspace_id uuid, p_from date, p_to date) returns jsonb
language sql stable security definer set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
             'payment_id', le.id, 'amount_cents', le.amount_cents, 'paid_on', le.occurred_on, 'method', coalesce(e.payload ->> 'method', ''),
             'payer', coalesce(nullif(m.managed_name, ''),
                               (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id and not public.member_profile_closed(m.id)), ''),
             'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                            from public.invoice_match_payments p join public.invoices i on i.id = p.invoice_id
                                           where p.payment_ledger_id = le.id), '[]'::jsonb))
           order by le.occurred_on, le.created_at, le.id), '[]'::jsonb)
    from public.ledger_entries le
    join public.events e on e.id = le.event_id
    join public.members m on m.id = le.member_id
   where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.category = 'payment' and le.amount_cents > 0
     and le.occurred_on between p_from and p_to and e.type = 'payment' and coalesce(e.payload ->> 'method', '') <> 'cash'
     and not exists (select 1 from public.payment_intents x where x.ledger_entry_id = le.id)
     and not exists (select 1 from public.bank_statement_lines l where l.payment_ledger_id = le.id)
     and not exists (select 1 from public.bank_line_receipts r where r.payment_ledger_id = le.id)
     and not exists (select 1 from public.ledger_credit_moves v where v.from_credit_id = le.id or v.reversal_ledger_id = le.id)
     and not public.payment_in_payout(le.id);
$$;

-- The paid bills for bank charges from p_from to p_to that no movement of the bank paid, each with what no payout used of
-- it: the fee of a payout may stand in the books through one of them. An equal amount is no proof, so the person says it.
create function public.fee_bills_open(p_workspace_id uuid, p_from date, p_to date) returns jsonb
language sql stable security definer set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object('purchase_id', d.id, 'supplier', su.name, 'reference', d.original_reference,
                                               'day', d.original_date, 'left_cents', x.left_cents) order by d.original_date, d.id), '[]'::jsonb)
    from public.purchase_documents d
    join public.expense_categories c on c.id = d.category_id and c.code = 'bank_charges'
    join public.purchase_obligations o on o.workspace_id = d.workspace_id and o.purchase_id = d.id and o.creditor_kind = 'supplier'
    join public.suppliers su on su.id = d.supplier_id
    cross join lateral (
      select o.amount_cents + coalesce((select sum(r.amount_cents) from public.bank_line_recorded_parts r where r.fee_purchase_id = d.id), 0) as left_cents) x
   where d.workspace_id = p_workspace_id and d.kind = 'bill' and d.state = 'approved' and d.gives_way_to is null
     and d.original_date between p_from and p_to and d.source_bank_line_id is null
     and d.currency = (select upper(w.currency_code) from public.workspaces w where w.id = p_workspace_id)
     and x.left_cents > 0
     and o.amount_cents <= coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a where a.obligation_id = o.id), 0)
     and not exists (select 1 from public.purchase_settlement_allocations a
                      where a.obligation_id = o.id
                        and (exists (select 1 from public.bank_statement_lines l where l.outgoing_payment_id = a.payment_id)
                             or exists (select 1 from public.bank_line_payments b where b.outgoing_payment_id = a.payment_id)));
$$;

-- What a movement has to do with payments recorded by hand: those it paid out and the bill its fee stands in, and for a
-- whole movement still open those it could pay out, back to p_back days before it; without p_back nothing is offered.
create function public.bank_line_recorded(l public.bank_statement_lines, p_payments jsonb, p_fee_bills jsonb, p_back int, p_fee_percent int) returns jsonb
language sql stable security definer set search_path to 'public'
as $$
  with line as (
    select greatest(l.booking_date, l.value_date) as day,
           p_back is not null and l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null
             and public.bank_line_left_cents(l) = l.amount_cents and not exists (select 1 from public.bank_line_entries_of(l.id))
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as open
  ), held as (
    select r.* from public.bank_line_recorded_parts r
     where r.line_id = l.id and r.original_part_id is null
       and not exists (select 1 from public.bank_line_recorded_parts b where b.original_part_id = r.id)
  )
  select jsonb_build_object(
    'recorded_payments', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'payment_id', le.id, 'amount_cents', h.amount_cents, 'paid_on', le.occurred_on, 'method', coalesce(e.payload ->> 'method', ''),
                 'payer', coalesce(nullif(m.managed_name, ''),
                                   (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id and not public.member_profile_closed(m.id)), ''),
                 'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                                from public.invoice_match_payments p join public.invoices i on i.id = p.invoice_id
                                               where p.payment_ledger_id = le.id), '[]'::jsonb))
               order by le.occurred_on, le.created_at, le.id)
          from held h join public.ledger_entries le on le.id = h.payment_ledger_id
          left join public.events e on e.id = le.event_id join public.members m on m.id = le.member_id), '[]'::jsonb),
    'recorded_fee_bill', (
        select jsonb_build_object('purchase_id', d.id, 'supplier', su.name, 'reference', d.original_reference, 'day', d.original_date, 'left_cents', -h.amount_cents)
          from held h join public.purchase_documents d on d.id = h.fee_purchase_id join public.suppliers su on su.id = d.supplier_id),
    'recorded_payment_candidates', coalesce((
        select jsonb_agg(d.v order by d.n)
          from line, jsonb_array_elements(p_payments) with ordinality d(v, n)
         where line.open and (d.v ->> 'paid_on') collate "C" between (line.day - p_back)::text and line.day::text), '[]'::jsonb),
    'recorded_fee_bill_candidates', coalesce((
        select jsonb_agg(d.v order by d.n)
          from line, jsonb_array_elements(p_fee_bills) with ordinality d(v, n)
         where line.open and (d.v ->> 'day') collate "C" between (line.day - p_back)::text and (line.day + p_back)::text), '[]'::jsonb),
    'payout_fee_percent', p_fee_percent);
$$;

-- restates 1548: 4 of 6 lines change
create or replace function public.bank_line_deposited_cents(p_line_id uuid) returns bigint
language sql stable security definer set search_path to 'public'
as $$
  -- what a movement carries that is in the books already: cash brought to the bank, card takings, payments recorded by hand
  select (coalesce((select sum(m.amount_cents) from public.till_deposit_matches m where m.line_id = p_line_id), 0)
          + coalesce((select sum(c.amount_cents) from public.till_card_matches c where c.line_id = p_line_id), 0)
          + coalesce((select sum(r.amount_cents) from public.bank_line_recorded_parts r where r.line_id = p_line_id), 0))::bigint;
$$;

create function public.bank_line_recorded_answer(p_line_id uuid) returns jsonb
language sql stable security definer set search_path to 'public'
as $$
  select jsonb_build_object('id', l.id, 'status', public.bank_line_status(l), 'left_cents', public.bank_line_left_cents(l), 'replayed', false)
         || public.bank_line_recorded(l, '[]'::jsonb, '[]'::jsonb, null, null)
    from public.bank_statement_lines l where l.id = p_line_id;
$$;

-- ── matching and taking back ──────────────────────────────────────────────────────────────────────────────────────
-- A movement is what a service paid out of p_payments, each whole. What it brought less is the fee the service kept:
-- booked now (p_fee_cents, exactly the difference), or in the books already as a part of the bill p_fee_purchase_id. Any
-- other difference is refused, and so is a movement that brought more.
create function public.match_bank_line_recorded_v1(p_line_id uuid, p_payments uuid[], p_fee_cents bigint, p_fee_purchase_id uuid, p_request_id uuid)
returns jsonb
language plpgsql security definer set search_path to 'public'
as $$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_digest text;
  v_done jsonb;
  v_ids uuid[] := array(select distinct x from unnest(p_payments) x where x is not null order by 1);
  v_found bigint;
  v_sum bigint;
  v_short bigint;
  v_category uuid;
  v_fee uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(jsonb_build_object('me', v_me, 'line', p_line_id, 'payments', v_ids, 'fee', p_fee_cents, 'bill', p_fee_purchase_id)::text);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'match_recorded_payments', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_line.amount_cents <= 0 then
    perform public.refuse('DKB02', '{"field": "line", "reason": "money_out"}'::jsonb, 'money out is no payout of a payment service');
  end if;
  if v_line.state <> 'open' or v_line.payment_ledger_id is not null or public.bank_line_left_cents(v_line) <> v_line.amount_cents
     or exists (select 1 from public.bank_line_entries_of(v_line.id)) then
    perform public.refuse('DKB01', '{"field": "line", "reason": "not_open"}'::jsonb, 'something was decided on this movement already');
  end if;
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    perform public.refuse('DKB02', '{"field": "currency", "reason": "not_the_business"}'::jsonb, 'the movement is in another currency than the business');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'recorded_payments'),
      'this movement is dated inside a closed period of the books');
  end if;
  if cardinality(v_ids) = 0 then
    perform public.refuse('DKB02', '{"field": "payments", "reason": "required"}'::jsonb, 'choose the payments this payout holds');
  end if;
  -- Two people at once: the payments are locked in one order, so the second waits here and then reads what the first left.
  perform 1 from public.ledger_entries le where le.id = any (v_ids) and le.workspace_id = v_ws order by le.id for update;
  select count(*), sum((o.v ->> 'amount_cents')::bigint) into v_found, v_sum
    from (select min(le.occurred_on) as first, max(le.occurred_on) as last from public.ledger_entries le where le.id = any (v_ids) and le.workspace_id = v_ws) d,
         jsonb_array_elements(public.recorded_payments_open(v_ws, d.first, d.last)) o(v) where (o.v ->> 'payment_id')::uuid = any (v_ids);
  if v_found <> cardinality(v_ids) then
    perform public.refuse('DKB02', '{"field": "payments", "reason": "changed"}'::jsonb,
      'a chosen payment changed meanwhile, or another movement holds it: read the list again');
  end if;
  v_short := v_sum - v_line.amount_cents;
  if v_short < 0 then
    perform public.refuse('DKB02', jsonb_build_object('field', 'payments', 'reason', 'too_much', 'open_cents', v_sum, 'over_cents', -v_short),
      'the movement brought more than these payments: choose a further one');
  end if;
  if (v_short = 0 and num_nonnulls(p_fee_cents, p_fee_purchase_id) > 0) or (v_short > 0 and num_nonnulls(p_fee_cents, p_fee_purchase_id) <> 1)
     or p_fee_cents <> v_short then
    perform public.refuse('DKB02', jsonb_build_object('field', 'payments', 'reason', 'difference', 'short_cents', v_short),
      'the movement brought less than these payments: say that the difference is the fee, or in which bill it is');
  end if;

  if p_fee_cents is not null then
    select c.id into v_category from public.expense_categories c
     where c.workspace_id = v_ws and c.code = 'bank_charges' and c.retired_at is null;
    if v_category is null then
      perform public.refuse('DKB02', '{"field": "fee", "reason": "no_bank_charges"}'::jsonb, 'the category for bank charges is not in use: take it into use first');
    end if;
    v_fee := (public.book_bank_line_v1(v_line.id, v_category, null, '', md5(p_request_id::text || ':fee')::uuid, p_fee_cents) ->> 'entry_id')::uuid;
  elsif p_fee_purchase_id is not null then
    perform 1 from public.purchase_documents d where d.id = p_fee_purchase_id and d.workspace_id = v_ws for update;
    if not exists (select 1 from public.purchase_documents d, jsonb_array_elements(public.fee_bills_open(v_ws, d.original_date, d.original_date)) b(v)
                    where d.id = p_fee_purchase_id and (b.v ->> 'purchase_id')::uuid = p_fee_purchase_id and (b.v ->> 'left_cents')::bigint >= v_short) then
      perform public.refuse('DKB02', '{"field": "fee", "reason": "bill_changed"}'::jsonb,
        'this bill is no paid bill for bank charges, or too little of it is left: read the list again');
    end if;
    insert into public.bank_line_recorded_parts (workspace_id, line_id, fee_purchase_id, amount_cents, request_id, actor_member_id)
    values (v_ws, v_line.id, p_fee_purchase_id, -v_short, p_request_id, v_me);
  end if;
  insert into public.bank_line_recorded_parts (workspace_id, line_id, payment_ledger_id, amount_cents, fee_entry_id, request_id, actor_member_id)
  select v_ws, v_line.id, le.id, le.amount_cents, v_fee, p_request_id, v_me from public.ledger_entries le where le.id = any (v_ids) order by le.id;
  return public.purchase_request_end(v_ws, p_request_id, 'match_recorded_payments', v_digest, public.bank_line_recorded_answer(v_line.id));
end;
$$;

-- The movement is open again and its payments can be chosen anew; the fee booked with it goes, a bill stays as it is.
create function public.unmatch_bank_line_recorded_v1(p_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb
language plpgsql security definer set search_path to 'public'
as $$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text;
  v_done jsonb;
  v_ids uuid[];
  v_fee uuid;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || v_reason);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'unmatch_recorded_payments', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  if v_reason = '' then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "required"}'::jsonb, 'state why the match is undone');
  end if;
  if char_length(v_reason) > 300 then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "too_long"}'::jsonb, 'the reason is longer than 300 characters');
  end if;
  v_ids := array(select r.id from public.bank_line_recorded_parts r
                  where r.line_id = v_line.id and r.original_part_id is null
                    and not exists (select 1 from public.bank_line_recorded_parts b where b.original_part_id = r.id));
  if cardinality(v_ids) = 0 then
    perform public.refuse('DKB01', '{"field": "line", "reason": "no_recorded_payments"}'::jsonb, 'this movement holds no payment recorded by hand');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_line.value_date, 'what', 'recorded_payments'),
      'this movement is dated inside a closed period of the books');
  end if;
  insert into public.bank_line_recorded_parts (workspace_id, line_id, payment_ledger_id, fee_purchase_id, amount_cents, fee_entry_id, original_part_id, reason, request_id, actor_member_id)
  select r.workspace_id, r.line_id, r.payment_ledger_id, r.fee_purchase_id, -r.amount_cents, r.fee_entry_id, r.id, v_reason, p_request_id, v_me
    from public.bank_line_recorded_parts r where r.id = any (v_ids) order by r.id;
  select r.fee_entry_id into v_fee from public.bank_line_recorded_parts r where r.id = any (v_ids) and r.fee_entry_id is not null limit 1;
  if v_fee is not null then
    perform public.unbook_bank_line_v1(v_line.id, v_reason, md5(p_request_id::text || v_fee::text)::uuid, v_fee);
  end if;
  return public.purchase_request_end(v_ws, p_request_id, 'unmatch_recorded_payments', v_digest, public.bank_line_recorded_answer(v_line.id));
end;
$$;

-- ── where a movement and a payment are read ───────────────────────────────────────────────────────────────────────
do $patch$
declare
  r record;
  v_new text;
begin
  for r in select * from (values
    ('bank_lines_standing', $a$      from public.till_card_matches c join moved m on m.id = c.line_id$a$, $b$      from public.till_card_matches c join moved m on m.id = c.line_id
    union all
    select r.line_id, 'deposit', r.amount_cents, false
      from public.bank_line_recorded_parts r join moved m on m.id = r.line_id$b$),
    ('bank_statement_lines_v1', $a$  v_back int;$a$, $b$  v_back int;
  v_recorded jsonb := '[]'::jsonb;
  v_fee_bills jsonb := '[]'::jsonb;
  v_paid_back int;$b$),
    ('bank_statement_lines_v1', $a$  v_opens_bills := public.is_owner_of(v_ws)$a$, $b$  -- the payments recorded by hand its movements could pay out, and the bills their fees could stand in
  if public.has_permission(v_ws, 'issueInvoices') then
    v_paid_back := (public.setting_value(v_ws, 'bank.match_window_days') #>> '{}')::int;
    select public.recorded_payments_open(v_ws, d.first - v_paid_back, d.last), public.fee_bills_open(v_ws, d.first - v_paid_back, d.last + v_paid_back)
      into v_recorded, v_fee_bills
      from (select min(greatest(x.booking_date, x.value_date)) as first, max(greatest(x.booking_date, x.value_date)) as last
              from public.bank_statement_lines x where x.statement_id = p_statement_id and x.amount_cents > 0) d;
  end if;
  v_opens_bills := public.is_owner_of(v_ws)$b$),
    ('bank_statement_lines_v1', $a$      || public.bank_line_till_cards(l, coalesce(v_cards, '[]'::jsonb), v_back)$a$,
     $b$      || public.bank_line_till_cards(l, coalesce(v_cards, '[]'::jsonb), v_back)
      || public.bank_line_recorded(l, v_recorded, v_fee_bills, v_paid_back, (public.setting_value(v_ws, 'bank.payout_fee_percent') #>> '{}')::int)$b$),
    ('bank_statement_candidates', $a$       and not exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = le.id)$a$,
     $b$       and not exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = le.id)
       and not public.payment_in_payout(le.id)$b$),
    ('attach_bank_line_payment_v1', $a$  if exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = v_credit.id) then$a$,
     $b$  if public.payment_in_payout(v_credit.id) or exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = v_credit.id) then$b$)
  ) as p(fn, old, new) loop
    v_new := pg_temp.anchor_replace(pg_get_functiondef(('public.' || r.fn)::regproc), r.old, r.new);
    if v_new is null then
      raise exception '% is not the function this patch was written for: %', r.fn, r.old using errcode = 'P0001';
    end if;
    execute v_new;
  end loop;
end
$patch$;

revoke execute on function public.bank_recorded_part_never_edited() from public, anon, authenticated;
revoke execute on function public.payment_in_payout(uuid) from public, anon, authenticated;
revoke execute on function public.recorded_payments_open(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.fee_bills_open(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.bank_line_recorded(public.bank_statement_lines, jsonb, jsonb, int, int) from public, anon, authenticated;
revoke execute on function public.bank_line_deposited_cents(uuid) from public, anon, authenticated;
revoke execute on function public.bank_line_recorded_answer(uuid) from public, anon, authenticated;
revoke execute on function public.match_bank_line_recorded_v1(uuid, uuid[], bigint, uuid, uuid) from public, anon;
revoke execute on function public.unmatch_bank_line_recorded_v1(uuid, text, uuid) from public, anon;
grant execute on function public.match_bank_line_recorded_v1(uuid, uuid[], bigint, uuid, uuid) to authenticated;
grant execute on function public.unmatch_bank_line_recorded_v1(uuid, text, uuid) to authenticated;

insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('bank_line_recorded_parts', 'actor_member_id', 'stays', null, 'says who did it, not whose it is');
select public.member_column_guards_set();

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1583);
