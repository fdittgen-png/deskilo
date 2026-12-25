-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one table; five helpers; bank_line_left_cents answers money in too; eleven functions restated whole with their
--  parameters unchanged and their answers extended; no row is changed)
--
-- One movement of the bank pays invoices of several customers. 245.00 of a card terminal are 160.00, 75.00 and 10.00 of
-- three customers: allocate_bank_line_v1 takes them in one request and writes one credit per customer, each exactly the
-- sum of that customer's parts.
--   The first credit stands in bank_statement_lines.payment_ledger_id as ever; every further one in bank_line_receipts.
--   What the parts leave over stays on the movement and is nobody's credit (bank_line_left_cents). It is still to do.
--   A request for one customer on a movement without a payment writes what it wrote: one credit of the whole movement.
--   Such a payment of a whole movement refuses another customer (DKB04) until it is taken back.
--   unmatch_bank_line_in_v1 takes back any payment that pays nothing any more, also one a match left. It is restated
--   with coded refusals; an unknown line and a missing right keep 42501, which bank_import_actor raises.
--   Undoing a part of a spread movement takes that customer's payment back in the same act once it pays nothing. A part
--   the business did not approve does the same.
-- The bank's day and reference reach the books for every payment of a movement (bank_line_facts, payment_bank_facts).
--
-- An app of the last release reads a spread movement as one that names one invoice, the last one its first payment pays;
-- its undoing acts on that payment alone. It never asks for several customers.

-- ── the payments of customers beyond a movement's first ────────────────────
create table public.bank_line_receipts (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  payment_ledger_id uuid not null references public.ledger_entries(id),
  member_id uuid not null,
  amount_cents int not null check (amount_cents > 0),
  actor_member_id uuid not null,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  constraint bank_line_receipts_payment unique (payment_ledger_id)
);
select public.ensure_system_columns('bank_line_receipts');
select public.ensure_table_guards('public.bank_line_receipts', array['viewFinances', 'issueInvoices'], null);
create index bank_line_receipts_line on public.bank_line_receipts (line_id);

-- The customers' payments the movement [l] carries: the one the line names, then the further ones.
create or replace function public.bank_line_receipts_of(l public.bank_statement_lines)
returns table (ledger_id uuid, is_first boolean) language sql stable security definer set search_path = public as $fn$
  select l.payment_ledger_id, true where l.payment_ledger_id is not null
  union all
  select r.payment_ledger_id, false from public.bank_line_receipts r where r.line_id = l.id;
$fn$;
revoke execute on function public.bank_line_receipts_of(public.bank_statement_lines) from public, anon, authenticated;

-- What is left of a movement, in or out: the one figure every reader uses.
CREATE OR REPLACE FUNCTION public.bank_line_left_cents(l bank_statement_lines)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when l.amount_cents > 0 then
    -- Money in: less what a supplier paid back with it and less every customer's payment made from it.
    l.amount_cents::bigint - public.bank_line_refunded_cents(l.id)
      - coalesce((select sum(le.amount_cents) from public.bank_line_receipts_of(l) r
                    join public.ledger_entries le on le.id = r.ledger_id), 0) else
    -l.amount_cents::bigint
      - coalesce((select p.amount_cents from public.outgoing_payments p where p.id = l.outgoing_payment_id), 0)
      - coalesce((select sum(b.amount_cents) from public.bank_line_payments b where b.line_id = l.id), 0) end;
$function$;
revoke execute on function public.bank_line_left_cents(public.bank_statement_lines) from public, anon, authenticated;

-- Whether the movement [l] is spread: its first payment is less than the movement, so what is left is nobody's credit.
create or replace function public.bank_line_is_spread(l public.bank_statement_lines)
returns boolean language sql stable security definer set search_path = public as $fn$
  select l.amount_cents > 0 and exists (
    select 1 from public.ledger_entries le where le.id = l.payment_ledger_id and le.amount_cents < l.amount_cents);
$fn$;
revoke execute on function public.bank_line_is_spread(public.bank_statement_lines) from public, anon, authenticated;

-- Takes the payment [p_ledger_id] of the movement [p_line_id] back: a correcting refund charge of the same amount on the
-- same customer, on record with the reason, which that customer cannot read. The movement forgets the payment; when it
-- was the first, the oldest further one takes its place. The caller authorised [p_me] and holds the lock of the line.
create or replace function public.bank_line_take_back(p_ws uuid, p_me uuid, p_line_id uuid, p_ledger_id uuid, p_reason text, p_request_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_credit public.ledger_entries;
  v_day date;
  v_back uuid;
  v_id uuid;
  v_next uuid;
  v_invoice uuid;
  v_by uuid;
  v_at timestamptz;
begin
  select * into v_credit from public.ledger_entries where id = p_ledger_id and workspace_id = p_ws for update;
  if exists (select 1 from public.invoice_match_payments p
              where p.payment_ledger_id = v_credit.id or p.credit_ledger_id = v_credit.id)
     or exists (select 1 from public.invoice_matches m
                 where m.payment_ledger_id = v_credit.id or m.credit_ledger_id = v_credit.id) then
    raise exception 'this payment is assigned to an invoice: undo that assignment first' using errcode = 'DKB04';
  end if;
  if exists (select 1 from public.ledger_credit_moves m
              where m.from_credit_id = v_credit.id or m.reversal_ledger_id = v_credit.id) then
    raise exception 'this payment was moved to another customer: move it back first' using errcode = 'DKB04';
  end if;
  -- A payment of the old kind is deducted by the invoice of its month: then it is spent there.
  if public.payment_left_cents(v_credit.id) is distinct from v_credit.amount_cents::bigint then
    raise exception 'an invoice of its month already deducted this payment: correct that invoice first' using errcode = 'DKB04';
  end if;
  v_day := coalesce(v_credit.occurred_on, public.book_local_day(p_ws, v_credit.created_at));
  if public.book_period_closed(p_ws, v_day) then
    raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKB06';
  end if;
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values (p_ws, v_credit.member_id, 'charge', 'refund', v_credit.amount_cents,
          left('Correction of a payment recorded from the bank: ' || coalesce(v_credit.description, ''), 200),
          v_credit.period, v_day, v_credit.allocation_mode)
  returning id into v_back;
  insert into public.bank_line_payment_reversals
    (workspace_id, line_id, payment_ledger_id, reversal_ledger_id, member_id, amount_cents, reason, request_id, actor_member_id)
  values (p_ws, p_line_id, v_credit.id, v_back, v_credit.member_id, v_credit.amount_cents, p_reason, p_request_id, p_me)
  returning id into v_id;

  delete from public.bank_line_receipts where line_id = p_line_id and payment_ledger_id = v_credit.id;
  if found then return v_id; end if;
  delete from public.bank_line_receipts
   where id = (select r.id from public.bank_line_receipts r where r.line_id = p_line_id
                order by r.created_datetime, r.amount_cents desc, r.id limit 1)
  returning payment_ledger_id into v_next;
  -- The line names the latest invoice its first payment pays, for an app that reads one.
  select p.invoice_id, e.actor_member_id, p.matched_at into v_invoice, v_by, v_at
    from public.invoice_match_payments p left join public.events e on e.id = p.event_id
   where p.payment_ledger_id = v_next order by p.matched_at desc, p.id desc limit 1;
  update public.bank_statement_lines
     set payment_ledger_id = v_next, invoice_id = v_invoice, matched_by_member_id = v_by, matched_at = v_at
   where id = p_line_id;
  return v_id;
end;
$fn$;
revoke execute on function public.bank_line_take_back(uuid, uuid, uuid, uuid, text, uuid) from public, anon, authenticated;

-- Takes back every payment of the spread movement [p_line_id] that pays nothing any more, so its amount is free on the
-- movement. Does nothing on a movement recorded whole for one customer. A request id stands in one record: each payment
-- takes an id made from [p_request_id] and itself, the same every time.
create or replace function public.bank_line_take_back_idle(p_ws uuid, p_me uuid, p_line_id uuid, p_reason text, p_request_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_ledger uuid;
begin
  for v_ledger in
    select r.ledger_id from public.bank_statement_lines l cross join lateral public.bank_line_receipts_of(l) r
     where l.id = p_line_id and public.bank_line_is_spread(l)
       and not exists (select 1 from public.invoice_match_payments p where p.payment_ledger_id = r.ledger_id)
     order by r.is_first, r.ledger_id
  loop
    perform public.bank_line_take_back(p_ws, p_me, p_line_id, v_ledger, p_reason,
      md5(p_request_id::text || v_ledger::text)::uuid);
  end loop;
end;
$fn$;
revoke execute on function public.bank_line_take_back_idle(uuid, uuid, uuid, text, uuid) from public, anon, authenticated;

-- ── Where a line stands: money in counts the parts of all its payments.
CREATE OR REPLACE FUNCTION public.bank_line_status(l bank_statement_lines)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when l.outgoing_payment_id is not null then
      case when public.bank_line_left_cents(l) > 0 then l.state else 'reconciled' end
    -- BK1 (#5204): money out that paid back a refunded credit note names it.
    when l.amount_cents < 0 and l.invoice_id is not null then 'reconciled'
    when l.amount_cents > 0 and public.bank_line_refunded_cents(l.id) >= l.amount_cents then 'matched'
    -- Money in counts the parts of every customer it is spread over against the whole movement.
    when l.payment_ledger_id is not null then
      (select case when bool_or(e.status = 'pending') then 'pending'
                   when sum(imp.amount_cents) >= l.amount_cents then 'matched'
                   else 'recorded' end
         from public.bank_line_receipts_of(l) r
         join public.invoice_match_payments imp on imp.payment_ledger_id = r.ledger_id
         left join public.events e on e.id = imp.event_id)
    else l.state end;
$function$;

-- ── Where money in went: each part with its customer, what is credit, and what is free on the movement.
CREATE OR REPLACE FUNCTION public.bank_line_money_in(l bank_statement_lines)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with credits as (
    select c.ledger_id, r.ledger_id as receipt_id
      from public.bank_line_receipts_of(l) r cross join lateral public.bank_receipt_credits(r.ledger_id) c
     where l.amount_cents > 0
  ), parts as (
    select p.id, p.workspace_id, p.invoice_id, p.matched_at, c.receipt_id,
           p.amount_cents - coalesce(made.amount_cents, 0) as amount_cents,
           coalesce(e.status = 'pending', false) as pending
      from credits c
      join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
      left join public.ledger_entries made on made.id = p.credit_ledger_id
      left join public.events e on e.id = p.event_id
  )
  select case when l.amount_cents > 0 then jsonb_build_object(
    'allocations', coalesce((
      select jsonb_agg(jsonb_build_object(
               'invoice_id', i.id, 'number', i.number, 'member_id', i.member_id, 'customer', i.member_name,
               'receipt_id', p.receipt_id, 'amount_cents', p.amount_cents,
               -- nothing is owed any more on an invoice voided, replaced by a settlement or written off
               'still_due_cents', case
                  when i.voided_at is not null or i.settled_by_invoice_id is not null
                    or exists (select 1 from public.invoice_matches m
                                where m.invoice_id = i.id and m.writeoff_at is not null) then 0
                  else greatest(public.invoice_still_due_cents(i.id), 0) end,
               'pending', p.pending,
               'day', public.book_local_day(p.workspace_id, p.matched_at))
               order by p.matched_at, p.id)
        from parts p join public.invoices i on i.id = p.invoice_id), '[]'::jsonb),
    'credit_left_cents', coalesce((select sum(public.payment_left_cents(c.ledger_id)) from credits c), 0)::bigint,
    -- what no customer's payment took: it is free for anybody
    'left_on_line_cents', case when l.state = 'open' then greatest(public.bank_line_left_cents(l), 0) else 0 end)
  else jsonb_build_object('allocations', null, 'credit_left_cents', null, 'left_on_line_cents', null) end;
$function$;

-- ── The bank's day and reference of an invoice, whichever payment of a movement pays it.
CREATE OR REPLACE FUNCTION public.bank_line_facts(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with lines as (
    select l.value_date, l.reference
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id
       and (exists (select 1 from public.invoice_match_payments pay
                    where pay.workspace_id = p_workspace_id and pay.invoice_id = p_invoice_id
                      and (pay.payment_ledger_id = l.payment_ledger_id
                           or exists (select 1 from public.bank_line_receipts r
                                       where r.line_id = l.id and r.payment_ledger_id = pay.payment_ledger_id)))
            -- a movement that paid one part of several says nothing about the credit note as a whole
            or (l.amount_cents < 0 and l.invoice_id = p_invoice_id
                and (l.refund_id is null
                     or -l.amount_cents = (select x.paid_cents - coalesce((select sum(r.amount_cents)
                                                    from public.credit_note_refunds r
                                                   where r.invoice_id = x.invoice_id and r.status = 'confirmed'
                                                     and r.way = 'credit'), 0)
                                             from public.invoice_matches x where x.invoice_id = p_invoice_id))))
  )
  select case when (select count(*) from lines) = 1 then
    (select jsonb_build_object('value_date', value_date)
            || case when reference <> '' then jsonb_build_object('bank_reference', reference) else '{}'::jsonb end
       from lines)
  else '{}'::jsonb end;
$function$;

-- ── The same of one payment.
CREATE OR REPLACE FUNCTION public.payment_bank_facts(p_workspace_id uuid, p_invoice_id uuid, p_payment_ledger_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object('value_date', min(l.value_date))
           || case when min(l.reference) <> '' then jsonb_build_object('bank_reference', min(l.reference)) else '{}'::jsonb end
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and (l.payment_ledger_id = p_payment_ledger_id
            or l.id = (select r.line_id from public.bank_line_receipts r where r.payment_ledger_id = p_payment_ledger_id))
       -- a payment named only by an old match never carried them
       and exists (select 1 from public.invoice_match_payments p
                    where p.workspace_id = p_workspace_id and p.invoice_id = p_invoice_id and p.payment_ledger_id = p_payment_ledger_id)
    having count(*) = 1), '{}'::jsonb);
$function$;

-- ── The statements: a movement with something left is still to do.
CREATE OR REPLACE FUNCTION public.bank_statements_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      'lines', (select count(*) from public.bank_statement_lines l where l.statement_id = s.id),
      -- #5136 decision 7: a customer's payment with no invoice ('recorded') waits in /invoices "To do".
      'open', (select count(*) from public.bank_statement_lines l
                where l.statement_id = s.id
                  and (public.bank_line_status(l) in ('open', 'review')
                       -- what several customers left over of a movement is nobody's: it is still to do here
                       or (l.payment_ledger_id is not null and public.bank_line_left_cents(l) > 0))))
      order by s.period_to desc, s.imported_at desc)
      from public.bank_statements s where s.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$;

-- ── The bank figures: what a spread movement has left is not recorded for anybody.
-- restates 1211: 3 of 142 lines change
CREATE OR REPLACE FUNCTION public.kpi_bank_movements(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_accounts jsonb; v_months jsonb; v_partial boolean; v_currencies jsonb;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  perform public.bank_import_actor(p_workspace_id, 'read');
  if not public.kpi_readable(p_workspace_id, 'cash.bank_inflows') then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'you may not read the bank figures');
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + make_interval(months => 23) then
    perform public.refuse('DKB02', '{"reason": "months"}'::jsonb,
      'the months must be YYYY-MM, from <= to, at most 24 months');
  end if;

  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_now_month := to_char(now() at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + make_interval(months => 1))::date - 1;

  with cover as (
    select s.account, s.currency, min(s.period_from) as first_day, max(s.period_to) as last_day,
           bool_or(s.period_to >= v_start and s.period_from <= v_cut) as touches
      from public.bank_statements s
     where s.workspace_id = p_workspace_id
     group by 1, 2
  ), covered as (
    -- every day of the months lies in a statement of the account
    select c.*, not exists (
             select 1 from generate_series(v_start, v_cut, make_interval(days => 1)) d(day)
              where not exists (select 1 from public.bank_statements s
                                 where s.workspace_id = p_workspace_id and s.account = c.account
                                   and s.currency = c.currency
                                   and d.day::date between s.period_from and s.period_to)) as covers
      from cover c
  ), lines as (
    select l.account, l.currency, to_char(l.booking_date, 'YYYY-MM') as month, l.amount_cents::bigint as amount,
           public.bank_line_status(l) as status,
           exists (select 1 from public.bank_line_closures c
                    where c.id = l.closure_id and c.ending = 'set_aside' and c.kind = 'own_transfer') as own_transfer,
           public.bank_line_left_cents(l) as left_cents
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and l.booking_date between v_start and v_cut
  ), per_month as (
    select x.account, x.currency, x.month,
           coalesce(sum(x.amount) filter (where x.amount > 0), 0) as in_c,
           coalesce(-sum(x.amount) filter (where x.amount < 0), 0) as out_c,
           coalesce(sum(x.left_cents) filter (where x.amount > 0 and x.status in ('open', 'review', 'recorded', 'pending')), 0) as un_in,
           coalesce(sum(x.left_cents) filter (where x.amount < 0 and x.status in ('open', 'review')), 0) as un_out,
           coalesce(sum(x.amount - x.left_cents) filter (where x.amount > 0 and x.status = 'recorded'), 0) as rec_in,
           coalesce(sum(x.amount) filter (where x.amount > 0 and x.status = 'set_aside'), 0) as sa_in,
           coalesce(-sum(x.amount) filter (where x.amount < 0 and x.status = 'set_aside'), 0) as sa_out,
           coalesce(sum(x.amount) filter (where x.amount > 0 and x.status = 'set_aside' and x.own_transfer), 0) as own_in,
           coalesce(-sum(x.amount) filter (where x.amount < 0 and x.status = 'set_aside' and x.own_transfer), 0) as own_out,
           count(*) as n
      from lines x
     where x.status <> 'duplicate'
     group by 1, 2, 3
  ), per_account as (
    select m.account, m.currency, sum(m.in_c) as in_c, sum(m.out_c) as out_c, sum(m.un_in) as un_in,
           sum(m.un_out) as un_out, sum(m.rec_in) as rec_in, sum(m.sa_in) as sa_in, sum(m.sa_out) as sa_out,
           sum(m.own_in) as own_in, sum(m.own_out) as own_out,
           sum(m.n) as n
      from per_month m
     group by 1, 2
  ), accounts as (
    select coalesce(c.account, a.account) as account, coalesce(c.currency, a.currency) as currency,
           c.first_day, c.last_day, coalesce(c.covers, false) as covers,
           coalesce(a.in_c, 0) as in_c, coalesce(a.out_c, 0) as out_c, coalesce(a.un_in, 0) as un_in,
           coalesce(a.un_out, 0) as un_out, coalesce(a.rec_in, 0) as rec_in, coalesce(a.sa_in, 0) as sa_in,
           coalesce(a.sa_out, 0) as sa_out, coalesce(a.n, 0) as n,
           coalesce(a.own_in, 0) as own_in, coalesce(a.own_out, 0) as own_out
      from covered c
      full join per_account a on a.account = c.account and a.currency = c.currency
     -- an account none of whose statements reaches into the months is not part of the answer
     where coalesce(c.touches, false) or a.account is not null
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'account', a.account, 'currency', a.currency, 'first_day', a.first_day, 'last_day', a.last_day,
           'covers_period', a.covers,
           'in_minor', a.in_c::text, 'out_minor', a.out_c::text,
           'unexplained_in_minor', a.un_in::text, 'unexplained_out_minor', a.un_out::text,
           'recorded_in_minor', a.rec_in::text,
           'set_aside_in_minor', a.sa_in::text, 'set_aside_out_minor', a.sa_out::text,
           'own_transfer_in_minor', a.own_in::text, 'own_transfer_out_minor', a.own_out::text,
           'lines', a.n) order by a.account, a.currency), '[]'::jsonb),
         coalesce(bool_or(not a.covers), false),
         (select coalesce(jsonb_agg(jsonb_build_object(
                   'month', m.month, 'account', m.account, 'currency', m.currency,
                   'in_minor', m.in_c::text, 'out_minor', m.out_c::text,
                   'unexplained_in_minor', m.un_in::text, 'unexplained_out_minor', m.un_out::text,
                   'recorded_in_minor', m.rec_in::text,
                   'set_aside_in_minor', m.sa_in::text, 'set_aside_out_minor', m.sa_out::text,
                   'lines', m.n) order by m.month, m.account, m.currency), '[]'::jsonb)
            from per_month m),
         -- One sum per currency. Several accounts leave out what only moved between them, on both sides; one account
         -- alone keeps every line it has.
         (select coalesce(jsonb_agg(jsonb_build_object(
                   'currency', s.currency, 'accounts', s.accounts, 'covers_period', s.covers,
                   'own_transfers_left_out', s.accounts > 1,
                   'in_minor', (s.in_c - case when s.accounts > 1 then s.own_in else 0 end)::text,
                   'out_minor', (s.out_c - case when s.accounts > 1 then s.own_out else 0 end)::text,
                   'unexplained_in_minor', s.un_in::text, 'unexplained_out_minor', s.un_out::text)
                   order by s.currency), '[]'::jsonb)
            from (select b.currency, count(*) as accounts, bool_and(b.covers) as covers, sum(b.in_c) as in_c,
                         sum(b.out_c) as out_c, sum(b.own_in) as own_in, sum(b.own_out) as own_out,
                         sum(b.un_in) as un_in, sum(b.un_out) as un_out
                    from accounts b group by b.currency) s)
    into v_accounts, v_partial, v_months, v_currencies
    from accounts a;

  if jsonb_array_length(v_accounts) = 0 then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'no_statements'::text;
  elsif v_partial then
    v_reasons := v_reasons || 'coverage_partial'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'cash.bank_movements', 'version', 1,
    'from', p_from, 'to', p_to, 'cutoff', v_cut,
    'accounts', v_accounts,
    'months', v_months,
    'currencies', v_currencies,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', now());
end
$function$;

-- ── A payment moved to another customer stays the movement's, first or further.
-- restates 0901: 2 of 114 lines change
CREATE OR REPLACE FUNCTION public.move_payment_credit_v1(p_credit_id uuid, p_to_member_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_credit public.ledger_entries;
  v_done public.ledger_credit_moves;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
  v_to public.members;
  v_to_name text;
  v_reversal uuid;
  v_new uuid;
  v_move uuid;
  v_day date;
begin
  -- Authorised first, locked after: an unknown credit reads as one the
  -- caller may not act on.
  select workspace_id into v_ws from public.ledger_entries where id = p_credit_id;
  if v_ws is null then raise exception 'you may not move this credit' using errcode = '42501'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = '22023';
  end if;
  select * into v_credit from public.ledger_entries where id = p_credit_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.ledger_credit_moves
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.from_credit_id <> p_credit_id or v_done.to_member_id <> p_to_member_id then
      raise exception 'this request id was already used for a different request' using errcode = '22023';
    end if;
    return jsonb_build_object('id', v_done.id, 'reversal_id', v_done.reversal_ledger_id,
      'credit_id', v_done.to_credit_id, 'replayed', true);
  end if;
  if v_reason = '' then raise exception 'a reason is required' using errcode = '22023'; end if;
  perform public.refuse_waiting_match_credit(p_credit_id);
  if v_credit.kind <> 'credit' or v_credit.category <> 'payment' then
    raise exception 'only a payment credit is moved' using errcode = '22023';
  end if;
  if exists (select 1 from public.ledger_credit_moves m where m.from_credit_id = p_credit_id
                                                       or m.reversal_ledger_id = p_credit_id) then
    raise exception 'this credit was already moved' using errcode = '22023';
  end if;
  if exists (select 1 from public.invoice_match_payments p
              where p.payment_ledger_id = p_credit_id or p.credit_ledger_id = p_credit_id)
     or exists (select 1 from public.invoice_matches m
                 where m.payment_ledger_id = p_credit_id or m.credit_ledger_id = p_credit_id) then
    raise exception 'this credit pays an invoice: undo the match first' using errcode = '22023';
  end if;
  if p_to_member_id = v_credit.member_id then
    raise exception 'the credit is already on this member' using errcode = '22023';
  end if;
  select * into v_to from public.members
   where id = p_to_member_id and workspace_id = v_ws;
  if v_to.id is null or v_to.status = 'exited' then
    raise exception 'unknown or departed member' using errcode = '22023';
  end if;
  -- #3346 — the biller never moves money onto, or off, their own account:
  -- the reason they write is the only trace, and it is theirs to write.
  if p_to_member_id = v_me or v_credit.member_id = v_me then
    raise exception 'you may not move a payment to or from your own account'
      using errcode = '42501';
  end if;
  if exists (select 1 from public.invoices i
              where v_credit.allocation_mode = 'legacy' and i.member_id = v_credit.member_id and i.period = v_credit.period
                and i.voided_at is null) then
    raise exception 'this month is already invoiced to the member: correct that invoice first'
      using errcode = '22023';
  end if;
  -- #3346 — the month must be open on the receiving side too: a credit
  -- landing in an invoiced month reaches the balance but never an invoice.
  if exists (select 1 from public.invoices i
              where v_credit.allocation_mode = 'legacy' and i.member_id = p_to_member_id and i.period = v_credit.period
                and i.voided_at is null) then
    raise exception 'this month is already invoiced to the receiving member: correct that invoice first'
      using errcode = '22023';
  end if;
  v_day := coalesce(v_credit.occurred_on, public.book_local_day(v_ws, v_credit.created_at));
  if public.book_period_closed(v_ws, v_day) then
    raise exception 'this credit is dated inside a closed period of the books' using errcode = '22023';
  end if;

  v_to_name := coalesce(nullif(v_to.managed_name, ''),
                        (select nullif(btrim(concat_ws(' ', p.first_name, p.last_name)), '')
                           from public.profiles p where p.id = v_to.user_id), '');
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values (v_ws, v_credit.member_id, 'charge', 'adjustment', v_credit.amount_cents,
          left('Payment moved to ' || coalesce(nullif(v_to_name, ''), 'another member') || ': ' || v_reason, 200),
          v_credit.period, v_day, v_credit.allocation_mode)
  returning id into v_reversal;
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values (v_ws, p_to_member_id, 'credit', 'payment', v_credit.amount_cents,
          v_credit.description, v_credit.period, v_day, v_credit.allocation_mode)
  returning id into v_new;
  insert into public.ledger_credit_moves
    (workspace_id, from_credit_id, reversal_ledger_id, to_credit_id, from_member_id, to_member_id,
     amount_cents, reason, request_id, actor_member_id)
  values (v_ws, p_credit_id, v_reversal, v_new, v_credit.member_id, p_to_member_id,
          v_credit.amount_cents, v_reason, p_request_id, v_me)
  returning id into v_move;
  -- The bank line that brought this money now names the right credit.
  update public.bank_statement_lines set payment_ledger_id = v_new
   where workspace_id = v_ws and payment_ledger_id = p_credit_id;
  update public.bank_line_receipts set payment_ledger_id = v_new, member_id = p_to_member_id
   where workspace_id = v_ws and payment_ledger_id = p_credit_id;
  return jsonb_build_object('id', v_move, 'reversal_id', v_reversal, 'credit_id', v_new, 'replayed', false);
end;
$function$;

-- ── A part that is refused leaves its amount on a spread movement.
CREATE OR REPLACE FUNCTION public.release_invoice_payment(p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
  v_settlement uuid;
  v_taken_by text;
  v_line uuid;
begin
  select * into v_event from public.events where id = p_event_id;
  if v_event.id is null then return; end if;
  -- The movement of a refused part is locked before the parts, in the order of the matching.
  select l.id into v_line from public.bank_statement_lines l
   where l.workspace_id = v_event.workspace_id
     and exists (select 1 from public.bank_line_receipts_of(l) r
                   join public.invoice_match_payments p on p.payment_ledger_id = r.ledger_id where p.event_id = p_event_id)
   for update;
  -- Deleting a credit deletes the parts it pays: an invoice that has one would lose its money without a word.
  v_taken_by := public.match_credit_taken_by(p_event_id);
  if v_taken_by is not null then
    perform public.refuse('DKI13', jsonb_build_object('number', v_taken_by),
      'the credit of this payment already pays an invoice: undo that first');
  end if;
  delete from public.ledger_entries
    where id = (select credit_ledger_id from public.invoice_matches
                 where event_id = p_event_id);
  delete from public.invoice_matches where event_id = p_event_id;
  delete from public.ledger_entries
    where id in (select credit_ledger_id
                   from public.invoice_match_payments
                  where event_id = p_event_id
                    and credit_ledger_id is not null);
  delete from public.invoice_match_payments where event_id = p_event_id;
  -- Of a movement spread over several customers, a refused part leaves its amount on the movement. In a closed period
  -- of the books nothing is taken back: the payment stays that customer's credit.
  if v_line is not null and v_event.actor_member_id is not null and not public.book_period_closed(v_event.workspace_id,
       (select value_date from public.bank_statement_lines where id = v_line)) then
    perform public.bank_line_take_back_idle(v_event.workspace_id, v_event.actor_member_id, v_line, 'not approved', p_event_id);
  end if;
  if coalesce(v_event.payload->>'kind', '') = 'settlement' then
    v_settlement := (v_event.payload->>'invoice_id')::uuid;
    update public.invoices set settled_by_invoice_id = null
      where settled_by_invoice_id = v_settlement;
    update public.invoices
       set voided_at = now(), voided_by_name = 'validation'
     where id = v_settlement and voided_at is null;
  end if;
end;
$function$;

-- ── Gives a movement to invoices, of one customer or of several.
-- restates 1290: 94 of 253 lines change
CREATE OR REPLACE FUNCTION public.allocate_bank_line_v1(p_line_id uuid, p_allocations jsonb, p_note text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_parts jsonb;
  v_digest text;
  v_part record;
  v_invoice public.invoices;
  v_member uuid;
  v_whole boolean;
  v_who record;
  v_need bigint;
  v_left bigint;
  v_ledger uuid;
  v_due bigint;
  v_note text := btrim(coalesce(p_note, ''));
  v_from uuid[];
  v_free bigint[];
  v_usable bigint;
  v_waiting bigint;
  v_i int := 1;
  v_rest bigint;
  v_take bigint;
  v_last uuid;
  v_answer jsonb;
begin
  -- Authorised first, locked after: an unknown line has no business, and the guard turns that away as it turns away
  -- a caller without the right.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  if jsonb_typeof(p_allocations) is distinct from 'array' then
    raise exception 'the parts are a list' using errcode = 'DKB02';
  end if;
  if jsonb_array_length(p_allocations) = 0 then
    raise exception 'no invoice to pay' using errcode = 'DKB02';
  end if;
  if exists (select 1 from jsonb_array_elements(p_allocations) x
              where coalesce(x ->> 'invoice_id', '') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
                 or coalesce(x ->> 'amount_cents', '') !~ '^[1-9][0-9]{0,9}$'
                 or coalesce(x ->> 'due_cents', '') !~ '^-?[0-9]{1,10}$') then
    raise exception 'each part names an invoice, a positive amount and the amount due that was seen' using errcode = 'DKB02';
  end if;
  if (select count(distinct lower(x ->> 'invoice_id')) from jsonb_array_elements(p_allocations) x)
     <> jsonb_array_length(p_allocations) then
    raise exception 'an invoice appears twice' using errcode = 'DKB02';
  end if;
  select jsonb_agg(jsonb_build_object('invoice_id', (x ->> 'invoice_id')::uuid, 'amount_cents', (x ->> 'amount_cents')::bigint,
                                      'due_cents', (x ->> 'due_cents')::bigint) order by n)
    into v_parts from jsonb_array_elements(p_allocations) with ordinality as a(x, n);
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'parts', v_parts, 'note', v_note)::text);

  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered first and changes nothing.
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'allocate_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    raise exception 'this movement carries the refund of a supplier: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice' using errcode = 'DKB02';
  end if;
  if v_line.state in ('review', 'duplicate') then
    raise exception 'this movement is to review, or a duplicate: it settles nothing' using errcode = 'DKB02';
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
  if public.bank_line_status(v_line) = 'pending' then
    raise exception 'a match of this movement awaits its validation: decide it there first' using errcode = 'DKB01';
  end if;

  -- The lock order of the matching: the invoices by id, then the payment, then the credits made from it.
  perform 1 from public.invoices
   where workspace_id = v_ws and id in (select (x ->> 'invoice_id')::uuid from jsonb_array_elements(v_parts) x)
   order by id for update;
  v_ledger := v_line.payment_ledger_id;
  if v_ledger is not null then
    select member_id into v_member from public.ledger_entries where id = v_ledger for update;
    perform 1 from public.ledger_entries
     where id in (select c.ledger_id from public.bank_line_receipts_of(v_line) r
                   cross join lateral public.bank_receipt_credits(r.ledger_id) c) order by id for update;
  end if;
  -- Recorded whole for one customer, the movement has nothing left for another.
  v_whole := v_ledger is not null and not public.bank_line_is_spread(v_line);

  -- Every part is judged before anything is written.
  for v_part in
    select (x ->> 'invoice_id')::uuid as invoice_id, (x ->> 'amount_cents')::bigint as amount,
           (x ->> 'due_cents')::bigint as seen
      from jsonb_array_elements(v_parts) with ordinality as a(x, n) order by n
  loop
    select * into v_invoice from public.invoices where id = v_part.invoice_id and workspace_id = v_ws;
    if v_invoice.id is null then
      raise exception 'unknown invoice' using errcode = 'DKB02';
    end if;
    if v_invoice.currency <> v_line.currency then
      raise exception 'the invoice is in another currency than the movement' using errcode = 'DKB02';
    end if;
    if v_invoice.member_id is null then
      raise exception 'an invoice names no customer' using errcode = 'DKB02';
    end if;
    if v_whole and v_invoice.member_id <> v_member then
      raise exception 'this payment is recorded for another customer: take it back first' using errcode = 'DKB04',
        detail = jsonb_build_object('reason', 'recorded_for', 'member_id', v_member, 'customer',
          (select coalesce(nullif(m.managed_name, ''),
                           (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), '')
             from public.members m where m.id = v_member))::text;
    end if;
    -- The amount due has one rule, the one the screen read: a figure that moved meanwhile asks for a new review.
    v_due := public.invoice_still_due_cents(v_invoice.id);
    if v_due <> v_part.seen then
      raise exception 'the amount due changed meanwhile' using errcode = 'DK409',
        detail = jsonb_build_object('invoice_id', v_invoice.id, 'seen_cents', v_part.seen, 'due_cents', v_due)::text;
    end if;
    if v_part.amount > v_due then
      raise exception 'a part is more than what is due on its invoice' using errcode = 'DKB02';
    end if;
    if v_invoice.settled_by_invoice_id is not null then
      raise exception 'the invoice is settled by another document' using errcode = 'DKB02';
    end if;
    -- One payment pays an invoice once: the matching would refuse a second part without a code the app can map.
    if exists (select 1 from public.bank_line_receipts_of(v_line) r
                cross join lateral public.bank_receipt_credits(r.ledger_id) c
                join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
               where p.invoice_id = v_invoice.id) then
      raise exception 'this receipt already pays this invoice: undo that part first' using errcode = 'DKB02';
    end if;
  end loop;

  -- One customer on a movement without a payment: the whole movement is that customer's, as an app in use knows it.
  if v_ledger is null and (select count(distinct i.member_id) from public.invoices i
                            where i.id in (select (x ->> 'invoice_id')::uuid from jsonb_array_elements(v_parts) x)) = 1 then
    select member_id into v_member from public.invoices where id = (v_parts -> 0 ->> 'invoice_id')::uuid;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
    values
      (v_ws, v_member, 'credit', 'payment', v_line.amount_cents::int,
       left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                     nullif(v_line.remittance, ''), v_line.transaction_id), 200),
       to_char(v_line.value_date, 'YYYY-MM'), v_line.value_date)
    returning id into v_ledger;
    update public.bank_statement_lines
       set payment_ledger_id = v_ledger, matched_by_member_id = v_me, matched_at = now()
     where id = p_line_id
    returning * into v_line;
    v_whole := true;
  end if;

  -- The customers, in the order of their first part: each pays from what their own payments of this movement still hold,
  -- and the rest from a further payment made of what the movement has left.
  for v_who in
    select i.member_id, sum((x ->> 'amount_cents')::bigint)::bigint as cents, min(n) as pos
      from jsonb_array_elements(v_parts) with ordinality as a(x, n)
      join public.invoices i on i.id = (x ->> 'invoice_id')::uuid
     group by i.member_id order by min(n)
  loop
    -- What the parts are paid from: the receipt first, then the credits made from it, oldest first.
    select array_agg(s.ledger_id order by s.is_receipt desc, s.created_at, s.ledger_id),
           array_agg(case when s.waiting then 0 else s.free end order by s.is_receipt desc, s.created_at, s.ledger_id),
           coalesce(sum(s.free) filter (where not s.waiting), 0), coalesce(sum(s.free) filter (where s.waiting), 0)
      into v_from, v_free, v_usable, v_waiting
      from (select c.ledger_id, c.waiting, c.ledger_id = r.ledger_id as is_receipt, le.created_at,
                   greatest(coalesce(public.payment_left_cents(c.ledger_id), 0), 0) as free
              from public.bank_line_receipts_of(v_line) r
              cross join lateral public.bank_receipt_credits(r.ledger_id) c
              join public.ledger_entries le on le.id = c.ledger_id
             where le.member_id = v_who.member_id) s;
    v_need := v_who.cents - v_usable;
    if v_need > 0 and v_need <= v_waiting then
      raise exception 'the credit of this movement awaits the validation of its match' using errcode = 'DKB01';
    end if;
    if v_need > 0 then
      v_left := case when v_whole then 0 else public.bank_line_left_cents(v_line) end;
      if v_need > v_left then
        raise exception 'the parts are more than what is left of the receipt' using errcode = 'DKB02';
      end if;
      -- Exactly this customer's parts; only an assignment spends it, never the invoice of a month.
      insert into public.ledger_entries
        (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
      values
        (v_ws, v_who.member_id, 'credit', 'payment', v_need::int,
         left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                       nullif(v_line.remittance, ''), v_line.transaction_id), 200),
         to_char(v_line.value_date, 'YYYY-MM'), v_line.value_date, 'explicit')
      returning id into v_ledger;
      if v_line.payment_ledger_id is null then
        update public.bank_statement_lines
           set payment_ledger_id = v_ledger, matched_by_member_id = v_me, matched_at = now()
         where id = p_line_id
        returning * into v_line;
      else
        insert into public.bank_line_receipts (workspace_id, line_id, payment_ledger_id, member_id, amount_cents, actor_member_id)
        values (v_ws, p_line_id, v_ledger, v_who.member_id, v_need::int, v_me);
      end if;
      v_from := v_from || v_ledger;
      v_free := v_free || v_need;
    end if;

    -- A part below the amount due needs a note: without one the bank's own text says where the money came from.
    v_i := 1;
    for v_part in
      select (x ->> 'invoice_id')::uuid as invoice_id, (x ->> 'amount_cents')::bigint as amount
        from jsonb_array_elements(v_parts) with ordinality as a(x, n)
        join public.invoices i on i.id = (x ->> 'invoice_id')::uuid
       where i.member_id = v_who.member_id order by n
    loop
      v_rest := v_part.amount;
      while v_rest > 0 loop
        while v_free[v_i] = 0 loop v_i := v_i + 1; end loop;
        v_take := least(v_rest, v_free[v_i]);
        perform public.match_invoice(v_part.invoice_id, v_from[v_i],
          case when v_take = public.invoice_still_due_cents(v_part.invoice_id) then 'exact' else 'under_accepted' end,
          coalesce(nullif(v_note, ''), nullif((select description from public.ledger_entries where id = v_line.payment_ledger_id), ''),
                   v_line.value_date::text), v_take::int);
        v_free[v_i] := v_free[v_i] - v_take;
        v_rest := v_rest - v_take;
        if v_from[v_i] = v_line.payment_ledger_id then v_last := v_part.invoice_id; end if;
      end loop;
    end loop;
  end loop;
  v_ledger := v_line.payment_ledger_id;

  -- An app of the last release reads one invoice, the last one the receipt itself pays, and undoes that one. A part paid
  -- from a credit is not that, and a line attached to a declared payment is detached instead: both leave it as it is.
  if v_last is not null
     and not exists (select 1 from public.bank_line_links k
                      where k.line_id = p_line_id and k.kind = 'declared' and k.payment_ledger_id = v_ledger
                        and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) then
    update public.bank_statement_lines
       set invoice_id = v_last, matched_by_member_id = v_me, matched_at = now()
     where id = p_line_id;
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  v_answer := jsonb_build_object('id', p_line_id, 'payment_ledger_id', v_ledger, 'replayed', false,
                                 'status', public.bank_line_status(v_line)) || public.bank_line_money_in(v_line);
  return public.request_finish(v_ws, p_request_id, 'allocate_bank_line_v1', v_digest, v_answer);
end;
$function$;

-- ── Undoes one part, whichever payment of the movement paid it.
CREATE OR REPLACE FUNCTION public.unallocate_bank_line_v1(p_line_id uuid, p_invoice_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
  v_digest text;
  v_part record;
  v_member uuid;
  v_n int := 0;
  v_cents bigint := 0;
  v_answer jsonb;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'invoice_id', p_invoice_id, 'reason', v_reason)::text);
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'unallocate_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  -- the undoing of a whole line keeps its request id in its own record
  if exists (select 1 from public.bank_line_unmatches where workspace_id = v_ws and request_id = p_request_id) then
    raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
  end if;
  if v_reason = '' then
    raise exception 'state why the part is undone' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice: undo its reconciliation' using errcode = 'DKB02';
  end if;
  select member_id into v_member from public.invoices where id = p_invoice_id and workspace_id = v_ws for update;
  -- The latest part first: the core lets the first payment of an invoice go last.
  for v_part in
    select p.payment_ledger_id, p.amount_cents, e.payload
      from public.bank_line_receipts_of(v_line) r
      cross join lateral public.bank_receipt_credits(r.ledger_id) c
      join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
      left join public.events e on e.id = p.event_id
     where p.invoice_id = p_invoice_id and p.workspace_id = v_ws
     order by p.matched_at desc, p.id desc
  loop
    -- A part the customer's own declaration made belongs to that payment: the line is detached from it instead.
    if v_part.payload ? 'claim_source' then
      raise exception 'the customer declared this part: detach the movement instead' using errcode = 'DKB04';
    end if;
    v_n := v_n + 1;
    -- Each payment undone has a record of its own, and a request id stands in one record: a further one takes an id
    -- made from the request and the payment, the same every time.
    perform public.bank_line_unmatch_part(v_ws, v_me, v_line, p_invoice_id, v_part.payment_ledger_id, v_reason,
      case when v_n = 1 then p_request_id else md5(p_request_id::text || v_part.payment_ledger_id::text)::uuid end);
    v_cents := v_cents + v_part.amount_cents;
    select * into v_line from public.bank_statement_lines where id = p_line_id;
  end loop;
  if v_n = 0 then
    raise exception 'this movement does not pay this invoice' using errcode = 'DKB01';
  end if;
  -- Of a movement spread over several customers the payment that pays nothing any more is taken back: its amount is free
  -- on the movement. The payment of a movement of one customer stays that customer's credit.
  perform public.bank_line_take_back_idle(v_ws, v_me, p_line_id, v_reason, p_request_id);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  v_answer := jsonb_build_object('id', p_line_id, 'invoice_id', p_invoice_id, 'member_id', v_member,
                                 'amount_cents', v_cents, 'payment_ledger_id', v_line.payment_ledger_id, 'replayed', false,
                                 'status', public.bank_line_status(v_line)) || public.bank_line_money_in(v_line);
  return public.request_finish(v_ws, p_request_id, 'unallocate_bank_line_v1', v_digest, v_answer);
end;
$function$;

-- ── Undoes what a movement paid, or takes its payment back.
-- restates 0660: 20 of 84 lines change
CREATE OR REPLACE FUNCTION public.unmatch_bank_line_in_v1(p_line_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_unmatches;
  v_taken public.bank_line_payment_reversals;
  v_credit uuid;
  v_taken_id uuid;
  v_answer jsonb;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
begin
  -- Authorised first, locked after: an unknown line has no business, and the guard turns that away as it turns away a
  -- caller without the right, with the one code an app in use knows as a missing right.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- The order of the locks is fixed: the line, the invoice, its links.
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unmatches
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'invoice_id', v_done.invoice_id,
      'payment_ledger_id', v_done.payment_ledger_id, 'unmatch_id', v_done.id,
      'status', public.bank_line_status(v_line));
  end if;
  select * into v_taken from public.bank_line_payment_reversals
   where workspace_id = v_ws and request_id = p_request_id;
  if v_taken.id is not null then
    if v_taken.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'invoice_id', null,
      'payment_ledger_id', v_taken.payment_ledger_id, 'reversal_id', v_taken.id,
      'status', public.bank_line_status(v_line));
  end if;
  -- BK1 (#5213): a line attached to a customer's declared payment is detached; the payment keeps its invoices.
  if exists (select 1 from public.bank_line_unlinks u where u.workspace_id = v_ws and u.request_id = p_request_id)
     or exists (select 1 from public.bank_line_links k
                 where k.line_id = v_line.id and k.kind = 'declared'
                   and k.payment_ledger_id = v_line.payment_ledger_id
                   and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) then
    return public.bank_line_unlink(v_ws, v_me, v_line.id, 'declared', v_reason, p_request_id);
  end if;
  if v_reason = '' then
    raise exception 'state why the match is undone' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice: undo its reconciliation' using errcode = 'DKB02';
  end if;
  if v_line.payment_ledger_id is null then
    raise exception 'this movement settles no invoice' using errcode = 'DKB01';
  end if;

  -- A payment that pays no invoice is taken back whole, whoever made it: taken from the movement for a customer, or left
  -- by a match that was undone or refused. The movement is open again with its full amount.
  v_credit := v_line.payment_ledger_id;
  if v_line.invoice_id is null
     or (not exists (select 1 from public.invoice_match_payments p where p.payment_ledger_id = v_credit)
         and not exists (select 1 from public.invoice_matches m where m.payment_ledger_id = v_credit)) then
    v_taken_id := public.bank_line_take_back(v_ws, v_me, p_line_id, v_credit, v_reason, p_request_id);
    select * into v_line from public.bank_statement_lines where id = p_line_id;
    return jsonb_build_object('id', v_line.id, 'invoice_id', null, 'payment_ledger_id', v_credit,
      'reversal_id', v_taken_id, 'status', public.bank_line_status(v_line));
  end if;

  v_answer := public.bank_line_unmatch_part(v_ws, v_me, v_line, v_line.invoice_id, v_credit, v_reason, p_request_id);
  -- Of a movement spread over several customers a payment that pays nothing any more leaves the movement.
  perform public.bank_line_take_back_idle(v_ws, v_me, p_line_id, v_reason, p_request_id);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return v_answer || jsonb_build_object('status', public.bank_line_status(v_line));
end;
$function$;

select public.set_deskilo_schema_version(1375);
