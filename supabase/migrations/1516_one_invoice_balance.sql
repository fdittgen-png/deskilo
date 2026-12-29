-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new keys in answers and one more state of an order's payment and of a deposit; an app that does not know them shows none)
--
-- One balance for each invoice. What was paid, what was given up, what waits for its approval, what may still be collected and what
-- goes back to the customer are worked out in one place, and the order, the customers' page, its sum, the overview, the customer's own
-- page and the reminders read it there. Until now a credit note left the list with its first payout, money that had been given up was
-- still asked for in the figures while the order said "paid", and a reminder could go out while the payment waited for its approval.
-- No record is rewritten: only what is worked out from the records changes.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- ── 1. the balance ───────────────────────────────────────────────────────
-- Where the money of one document stands, in its own currency. For an invoice, total (its credit notes taken off) is paid + given_up +
-- waiting + to_collect. An overpayment is no figure below zero: paid, or waiting, is then more than total and to_collect is 0; what is
-- to go back stands on the credit note. paid is less what was paid back, and below zero only when more went back than ever came in.
-- For a credit note only to_pay_back and payout_waiting speak. On a cancelled document, or one another invoice settles, nothing is open.
create function public.invoice_balance(p_invoice_id uuid)
returns table (total bigint, paid bigint, credited bigint, given_up bigint, waiting bigint, to_collect bigint,
               to_pay_back bigint, payout_waiting bigint, currency text)
language plpgsql stable security definer set search_path = public as $fn$
#variable_conflict use_column
begin
  -- written so that its plan is kept: the lists ask it once for each invoice
  return query
  select case when i.total_cents < 0 then 0 else i.total_cents - c.credited end::bigint,
         case when i.total_cents < 0 then 0 else s.settled - c.credited + w.kept end::bigint,
         case when i.total_cents < 0 then 0 else c.credited end::bigint,
         case when m.writeoff_at is not null then o.rest else 0 end::bigint,
         case when o.live then w.waiting else 0 end::bigint,
         case when m.writeoff_at is null then o.rest else 0 end::bigint,
         -- a first payout that waits is in the match, and off what is due, already; a further one is not
         case when i.total_cents < 0 and i.voided_at is null and i.settled_by_invoice_id is null
              then greatest(public.credit_note_refund_due_cents(i.id) - b.further, 0) else 0 end::bigint,
         case when i.voided_at is null and i.settled_by_invoice_id is null then b.further + b.first else 0 end::bigint,
         i.currency
    from public.invoices i
    left join public.invoice_matches m on m.invoice_id = i.id
    -- the credit notes that count, as invoice_settled_cents reads them
    cross join lateral (
      select case when i.total_cents < 0 then 0 else coalesce(-sum(n.total_cents), 0) end::bigint as credited
        from public.invoices n
       where n.workspace_id = i.workspace_id and n.credit_of_invoice_id = i.id and n.total_cents < 0
         and n.currency = i.currency and n.voided_at is null and n.settled_by_invoice_id is null) c
    cross join lateral (select case when i.total_cents < 0 then 0 else public.invoice_settled_cents(i.id) end as settled) s
    -- the payments that wait: the first is its match, and has a row of its own as well; every further one is a row alone. What such a
    -- payment leaves as a credit (kept) is booked with the request, and paid nothing back yet.
    cross join lateral (
      select coalesce(sum(x.cents), 0)::bigint as waiting,
             coalesce(sum((select l.amount_cents from public.ledger_entries l
                            where l.id = x.credit and l.kind = 'credit' and l.category = 'adjustment')), 0)::bigint as kept
        from (select m.paid_cents as cents, m.credit_ledger_id as credit where i.total_cents >= 0 and m.status <> 'confirmed'
              union all
              select p.amount_cents, p.credit_ledger_id
                from public.invoice_match_payments p join public.events e on e.id = p.event_id
               where i.total_cents >= 0 and p.invoice_id = i.id and e.status = 'pending'
                 and coalesce(e.payload ->> 'additional', 'false') = 'true') x) w
    -- what neither a payment, a credit note nor a payment that waits covers
    cross join lateral (
      select v.live, case when v.live then greatest(i.total_cents - s.settled - w.waiting, 0) else 0 end as rest
        from (select i.total_cents >= 0 and i.voided_at is null and i.settled_by_invoice_id is null as live) v) o
    cross join lateral (
      select case when i.total_cents < 0 and m.status <> 'confirmed' and m.resolution = 'refunded' then abs(m.paid_cents) else 0 end as first,
             case when i.total_cents < 0 then coalesce((
               select sum(r.amount_cents) from public.credit_note_refunds r
                where r.invoice_id = i.id and r.status = 'pending'
                  and not (m.id is not null and m.status <> 'confirmed' and m.event_id is not distinct from r.event_id)), 0) else 0 end as further) b
   where i.id = p_invoice_id;
end
$fn$;
revoke execute on function public.invoice_balance(uuid) from public, anon, authenticated;
comment on function public.invoice_balance(uuid) is
  'Internal: where the money of one invoice or credit note stands. Who shows it checks the right to read it first.';

-- The same for many invoices at once, for a page or a calendar that shows a list of them: one line for each invoice named that exists,
-- in no order. It asks the balance of one, so that there is one rule and not two.
create function public.invoice_balances(p_invoice_ids uuid[])
 returns table(invoice_id uuid, total bigint, paid bigint, credited bigint, given_up bigint, waiting bigint, to_collect bigint,
               to_pay_back bigint, payout_waiting bigint, currency text)
 language sql
 stable security definer
 set search_path to 'public'
as $fn$
  select n.id, b.total, b.paid, b.credited, b.given_up, b.waiting, b.to_collect, b.to_pay_back, b.payout_waiting, b.currency
    from (select distinct x.id from unnest(p_invoice_ids) x(id)) n
   cross join lateral public.invoice_balance(n.id) b
$fn$;
revoke execute on function public.invoice_balances(uuid[]) from public, anon, authenticated;
comment on function public.invoice_balances(uuid[]) is
  'Internal: invoice_balance for many invoices at once. Who shows it checks the right to read each of them first.';

-- The same sum as before, in a language that keeps its plan: the lists ask it once for each invoice.
CREATE OR REPLACE FUNCTION public.invoice_settled_cents(p_invoice_id uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return (select (coalesce((select sum(-c.total_cents - coalesce(abs(r.paid_cents), 0))
                      from public.invoices c
                      left join public.invoice_matches r on r.invoice_id = c.id and r.resolution = 'refunded'
                     where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.total_cents < 0
                       and c.currency = i.currency and c.voided_at is null and c.settled_by_invoice_id is null), 0)
          + coalesce((select m.paid_cents from public.invoice_matches m
                       where m.invoice_id = i.id and m.status = 'confirmed'), 0)
          - coalesce((select sum(le.amount_cents) from public.ledger_entries le
                       where le.kind = 'credit' and le.category = 'adjustment'
                         and le.id in (select p.credit_ledger_id from public.invoice_match_payments p
                                        where p.invoice_id = i.id
                                       union
                                       select m.credit_ledger_id from public.invoice_matches m
                                        where m.invoice_id = i.id)), 0))::bigint
    from public.invoices i where i.id = p_invoice_id);
end
$function$;

-- What may still be collected on an invoice: nothing once its rest was given up, once it was cancelled or once another invoice settles
-- it. "What was not paid" is another question: to_collect + given_up of the balance.
-- restates 1299
create or replace function public.invoice_still_due_cents(p_invoice_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select b.to_collect from public.invoice_balance(p_invoice_id) b
$fn$;
comment on function public.invoice_still_due_cents(uuid) is
$c$What may still be collected on an invoice (to_collect of invoice_balance). Its callers, each with its question:
- a payment is taken, matched, claimed or opened for it (allocate_bank_line_v1, apply_payment_claim, apply_payment_to_invoices,
  counter_invoice_payment_v1, counter_invoice_payment_reverse_v1, invoice_match_blocker, match_invoice_part, offset_member_claim_v1,
  open_payment_intent, open_standalone_payment_intent_v1, payment_claim_charge_state, payment_invoice_capacity_v1, record_payment,
  record_standalone_payment_v1, take_invoice_payment_v1, session_deposits_on_capture, session_place_purchases_on_capture): collected.
- it is shown as what is still owed (bank_line_money_in, former_member_customer_facts_v1, my_finance_overview, my_finance_overview_v2,
  preview_invoice_credit_note_v1, stock_trace_step): collected.
- a deposit holds its order, or takes a part of an advance (order_deposit_unpaid_refused, customer_order_prepaid_minor): collected; the
  final invoice takes off the whole deposit, given up or not.
- the rest is given up (request_invoice_writeoff, invoice_match_writeoff_amount): collected, read before the row says it was given up.
What was not paid, or several figures, is asked of invoice_balance: project_overview, project_documents, recheck_invoice_payment_part, quote_deposit_json,
order_deposits_json, standalone_invoice_deposit_lines, customer_order_payment, invoice_dunning_state_core, business_receivable_rows,
kpi_open_receivables.$c$;

-- ── 2. the customers' page and the overview ──────────────────────────────
-- The invoices with something to collect or waiting, and the credit notes with something to pay back or a payout that waits. The answer
-- has one column more, so the function is made again with the rights it had.
drop function public.business_receivable_rows(uuid);
CREATE FUNCTION public.business_receivable_rows(p_workspace_id uuid)
 RETURNS TABLE(id uuid, number text, issued_at timestamp with time zone, due_on date, member_id uuid, member_name text, currency text, total_cents bigint, still_due_cents bigint, awaiting_cents bigint, bucket text, payout_waiting_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with claimed as materialized (
    select distinct o.invoice_id from public.open_claim_invoices(p_workspace_id) o
  ), base as (
    select i.id, i.number, i.issued_at,
           (select max(mat.due_on) from public.invoice_maturities mat
             where mat.invoice_id = i.id) as due_on,
           public.member_record_kept(i.member_id) as member_id, i.member_name, i.currency, i.total_cents::bigint as total_cents,
           -- a credit note is listed until nothing is left to pay back and no payout of it waits
           b.to_pay_back as refund_due, b.payout_waiting, b.to_collect as still_due, b.waiting as awaiting,
           exists (select 1 from claimed c where c.invoice_id = i.id) as in_claim,
           public.invoice_payment_received(i.id) as received
      from public.invoices i
     cross join lateral public.invoice_balance(i.id) b
     where i.workspace_id = p_workspace_id
       and i.voided_at is null and i.settled_by_invoice_id is null
  )
  select b.id, b.number, b.issued_at, b.due_on, b.member_id, b.member_name,
         b.currency, b.total_cents,
         case when b.total_cents < 0 then b.refund_due else b.still_due end::bigint,
         case when b.total_cents < 0 then 0 else b.awaiting end::bigint,
         case when b.total_cents < 0 then 'refund_due'
              when b.received then 'received_unmatched'
              when b.in_claim then 'declared'
              when b.still_due > 0 then 'to_collect'
              else 'awaiting' end,
         b.payout_waiting
    from base b
   where (b.total_cents < 0 and (b.refund_due > 0 or b.payout_waiting > 0))
      or (b.total_cents >= 0 and (b.still_due > 0 or b.awaiting > 0));
$function$;
revoke execute on function public.business_receivable_rows(uuid) from public, anon, authenticated;

-- The sums of that list, one row for each currency.
select pg_temp.patch('public.business_receivables_summary_v1(uuid)', array[
  array[$a$           'refund_due_cents', t.refund,
$a$, $a$           'refund_due_cents', t.refund,
           -- a payout that waits for its approval: neither offered again nor part of what customers owe
           'refund_waiting_cents', t.refund_waiting,
$a$],
  array[$a$                 coalesce(sum(r.still_due_cents) filter (where r.bucket = 'refund_due'), 0) as refund,
$a$, $a$                 coalesce(sum(r.still_due_cents) filter (where r.bucket = 'refund_due'), 0) as refund,
                 coalesce(sum(r.payout_waiting_cents), 0) as refund_waiting,
$a$]]);

-- The list, one page after the other: a payout that waits stands beside what can still be paid back.
select pg_temp.patch('public.business_receivables_page_v1(uuid,text,text,timestamptz,uuid,integer)', array[array[
  $a$'awaiting_cents', awaiting_cents, 'state', bucket$a$,
  $a$'awaiting_cents', awaiting_cents, 'refund_waiting_cents', payout_waiting_cents, 'state', bucket$a$]]);

-- What customers owe, on the overview.
-- restates 1361
CREATE OR REPLACE FUNCTION public.kpi_open_receivables(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sales.open_receivables', p_from, p_to);
begin
  perform public.require_overview_functions(p_workspace_id, array['invoicing']);
  return public.overview_money_figure('sales.open_receivables', p_from, p_to, v_scope, (
    select jsonb_agg(jsonb_build_object('currency', t.currency, 'amount_minor', t.amount::text, 'count', t.n))
      -- The sum of the customers' page: what may still be collected and what waits, by the one rule of an invoice's balance.
      from (with o as materialized (
                    select i.currency, b.to_collect as still_due, b.waiting as awaiting
                      from public.invoices i
                     cross join lateral public.invoice_balance(i.id) b
                     where i.workspace_id = p_workspace_id and i.voided_at is null
                       and i.settled_by_invoice_id is null and i.total_cents >= 0)
            select o.currency, sum(o.still_due + o.awaiting) as amount, count(*) as n
              from o where o.still_due > 0 or o.awaiting > 0 group by o.currency) t));
end
$function$;

-- The customer's own page: a payout that waits is named apart from what still comes back.
select pg_temp.patch('public.my_finance_overview_v2()', array[
  array[$a$                then public.credit_note_refund_due_cents(i.id) end as refund_due_cents,$a$,
        $a$                then (select b.to_pay_back from public.invoice_balance(i.id) b) end as refund_due_cents,
           case when i.total_cents < 0
                then (select b.payout_waiting from public.invoice_balance(i.id) b) end as refund_waiting_cents,$a$],
  array[$a$'refund_due_cents', a.refund_due_cents, 'awaiting_cents'$a$,
        $a$'refund_due_cents', a.refund_due_cents, 'refund_waiting_cents', a.refund_waiting_cents, 'awaiting_cents'$a$]]);

-- ── 3. the order and its deposit ─────────────────────────────────────────
-- The payment of an order's invoice: what was paid, what is open, what was given up.
-- restates 1284
CREATE OR REPLACE FUNCTION public.customer_order_payment(o customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object(
             -- given up is a word of its own: such an order was never paid, and nothing is asked for it any more
             'state', case when x.voided then 'void'
                           when x.open_minor > 0 then case when x.paid_minor = 0 then 'unpaid' else 'partly' end
                           when x.credited > 0 and x.owed <= 0 then 'credited'
                           when x.given_up > 0 then 'given_up' else 'paid' end,
             'invoice_id', x.invoice_id, 'paid_minor', x.paid_minor, 'open_minor', x.open_minor, 'given_up_minor', x.given_up)
      from (select v.id as invoice_id, v.voided_at is not null as voided, b.credited, b.total as owed, b.given_up,
                   -- an overpayment pays what is owed, no more
                   case when v.voided_at is null then greatest(least(b.paid, b.total), 0) else 0 end as paid_minor,
                   -- a payment that waits for its approval has paid nothing yet: it is open
                   case when v.voided_at is null then greatest(b.total - b.paid - b.given_up, 0) else 0 end as open_minor
              from public.customer_order_invoicings i
              join public.invoices v on v.id = i.invoice_id
             cross join lateral public.invoice_balance(v.id) b
             where i.order_id = o.id) x),
    jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0, 'open_minor', 0, 'given_up_minor', 0))
  || (select jsonb_build_object(
               'advance_minor', coalesce(sum(a.left_minor), 0),
               -- one that counts and has no credit yet awaits its confirmation
               'advance_pending_minor', coalesce(sum(a.counted_minor) filter (where a.payment_id is null), 0),
               'advances', coalesce(jsonb_agg(jsonb_build_object('payment_id', a.payment_id, 'left_minor', a.left_minor)
                                              order by a.recorded_at, a.payment_id)
                                    filter (where a.left_minor > 0), '[]'::jsonb))
        from public.customer_order_advances(o) a) || public.order_deposits_json(o);
$function$;

-- The deposit that stands on a quote. One whose rest was given up is neither paid nor waiting: it has a word of its own.
CREATE OR REPLACE FUNCTION public.quote_deposit_json(p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'invoice_id', i.id, 'number', i.number, 'percent', d.percent, 'amount_minor', d.amount_minor,
           'net_minor', a.net, 'vat_minor', d.amount_minor - a.net, 'currency', d.currency,
           'credited_minor', c.credited, 'due_minor', s.due, 'given_up_minor', b.given_up,
           'state', case when s.due <= 0 and b.given_up > 0 then 'given_up' when s.due <= 0 then 'paid'
                         when q.awaiting then 'awaiting_approval'
                         when s.due < d.amount_minor - c.credited then 'partly' else 'unpaid' end,
           'asked_on', (d.asked_at at time zone w.timezone)::date, 'due_on', i.due_on,
           'paid_on', case when s.due <= 0 and b.given_up = 0 then (p.paid_at at time zone w.timezone)::date end)
    from public.quote_deposit_standing(p_quote_id) d
    join public.invoices i on i.id = d.invoice_id
    join public.workspaces w on w.id = d.workspace_id
    cross join lateral (select sum(public.invoice_line_net_cents(l))::bigint as net from jsonb_array_elements(i.lines) l) a
    cross join lateral (select coalesce(-sum(n.total_cents), 0)::bigint as credited from public.invoices n
                         where n.workspace_id = i.workspace_id and n.credit_of_invoice_id = i.id and n.voided_at is null) c
    cross join lateral public.invoice_balance(i.id) b
    -- what was neither paid nor given up
    cross join lateral (select greatest(b.total - b.paid - b.given_up, 0)::bigint as due) s
    -- payments that await their approval cover the rest, or a payment was recorded for this invoice that nobody has decided yet
    cross join lateral (select (b.waiting > 0 and b.to_collect <= 0) or exists (
        select 1 from public.events e
         where e.workspace_id = i.workspace_id and e.type = 'payment' and e.status = 'pending'
           and e.payload -> 'claim' @> jsonb_build_array(jsonb_build_object('invoice_id', i.id))) as awaiting) q
    -- the last confirmed payment: one made in parts is paid with its last part
    cross join lateral (select max(x.matched_at) as paid_at from (
        select m.matched_at from public.invoice_matches m where m.invoice_id = i.id and m.status = 'confirmed'
        union all select y.matched_at from public.invoice_match_payments y left join public.events e on e.id = y.event_id
         where y.invoice_id = i.id and e.status is distinct from 'pending') x) p
$function$;

-- The deposit invoices of an order.
-- restates 1467
CREATE OR REPLACE FUNCTION public.order_deposits_json(p_order customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'deposits', coalesce((select jsonb_agg(jsonb_build_object(
        'invoice_id', i.id, 'number', i.number, 'amount_minor', i.total_cents, 'vat_minor', i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l),
        'due_minor', greatest(b.total - b.paid - b.given_up, 0), 'given_up_minor', b.given_up, 'from_payment', d.payment_ledger_id is not null,
        'asked_on', (d.asked_at at time zone w.timezone)::date) order by d.asked_at, d.id)
      from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d
      join public.invoices i on i.id = d.invoice_id join public.workspaces w on w.id = d.workspace_id
     cross join lateral public.invoice_balance(i.id) b), '[]'::jsonb),
    -- whether a payment that is confirmed now makes its deposit invoice: the page says so while one waits
    'deposits_apply', public.order_deposit_applies(p_order),
    'deposits_none_reason', public.order_deposit_none_reason(p_order.workspace_id, public.workspace_today(p_order.workspace_id)),
    'deposits_missing', coalesce((select jsonb_agg(jsonb_build_object('payment_id', a.payment_id, 'amount_minor', a.left_minor,
        'missing', to_jsonb(string_to_array(p.deposit_missing, ','))) order by a.recorded_at, a.payment_id)
      from public.customer_order_advances(p_order) a join public.customer_order_payments p on p.event_id = a.event_id
     where p.deposit_missing is not null and a.left_minor > 0), '[]'::jsonb))
$function$;

-- Refuses money on an order while money can still come in on one of its deposits.
-- restates 1467
CREATE OR REPLACE FUNCTION public.order_deposit_unpaid_refused(p_order customer_orders)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v record;
begin
  select i.number, public.invoice_still_due_cents(i.id) as due into v
    from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d join public.invoices i on i.id = d.invoice_id
   where public.invoice_still_due_cents(i.id) > 0 -- a rest that was given up holds nothing
   order by d.asked_at limit 1;
  if v.number is not null then
    perform public.refuse('DKQ23', jsonb_build_object('number', v.number, 'due_minor', v.due), 'a deposit of this order is unpaid');
  end if;
end
$function$;

-- A deposit is taken off the final invoice once nothing of it is open any more, paid or given up; it is taken off whole.
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', array[array[
  $a$    if public.invoice_settled_cents(v_d.invoice_id) < (select i.total_cents from public.invoices i where i.id = v_d.invoice_id) then$a$,
  $a$    if (select b.total > b.paid + b.given_up from public.invoice_balance(v_d.invoice_id) b) then$a$]]);

-- A project keeps counting money that was given up as not paid.
select pg_temp.patch('public.project_overview(uuid,uuid)', array[array[
  $a$public.invoice_still_due_cents(i.id) due$a$,
  $a$(select b.to_collect+b.given_up from public.invoice_balance(i.id) b) due$a$]]);

-- The invoices in the list of a project: the word of the order, by the same figures.
select pg_temp.patch('public.project_documents(uuid,uuid)', array[array[
  $a$    case when i.voided_at is not null then 'void' when c.credited>0 and i.total_cents<=c.credited then 'credited' when i.total_cents<=c.credited then 'paid'
     when m.status='confirmed' and (m.resolution<>'under_accepted' or m.writeoff_at is not null or m.paid_cents>=i.total_cents-c.credited) then 'paid'
     when m.status='confirmed' and m.paid_cents>0 then 'partly' else 'unpaid' end,i.order_id,i.created_datetime,2
   from issued i left join public.invoice_matches m on m.invoice_id=i.id
    cross join lateral (select coalesce(-sum(n.total_cents),0) credited from public.invoices n where n.workspace_id=w and n.credit_of_invoice_id=i.id and n.voided_at is null) c$a$,
  $a$    case when i.voided_at is not null then 'void' when b.total-b.paid-b.given_up>0 then case when b.paid>0 then 'partly' else 'unpaid' end
     when b.credited>0 and b.total<=0 then 'credited' when b.given_up>0 then 'given_up' else 'paid' end,i.order_id,i.created_datetime,2
   from issued i cross join lateral public.invoice_balance(i.id) b$a$]]);

-- ── 4. giving up and a payment that waits ────────────────────────────────
-- Refuses to give up the rest of an invoice while a payment of it waits for its approval: that is decided first.
create function public.invoice_writeoff_waiting_refused(p_invoice_id uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_waiting bigint := (select b.waiting from public.invoice_balance(p_invoice_id) b);
begin
  if v_waiting > 0 then
    perform public.refuse('DKI17', jsonb_build_object('waiting_cents', v_waiting), 'a payment of this invoice waits for its approval');
  end if;
end
$fn$;
revoke execute on function public.invoice_writeoff_waiting_refused(uuid) from public, anon, authenticated;

-- Asks for the rest of an invoice to be given up.
-- restates 0144: the refusals name their codes
CREATE OR REPLACE FUNCTION public.request_invoice_writeoff(p_invoice_id uuid, p_reason text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_actor public.members;
  v_id uuid;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.id is null then perform public.refuse('DKN04', null, 'unknown invoice'); end if;
  -- #816 — the same permission as every other invoicing act; the
  -- message the client already maps.
  begin
    v_actor := public.issuing_member(v_invoice.workspace_id);
  exception when raise_exception then
    raise exception 'only admins may cancel outstanding amounts' using errcode = 'DKN01';
  end;
  -- before the match is read: the first payment that waits is a match that is not confirmed
  perform public.invoice_writeoff_waiting_refused(p_invoice_id);
  select * into v_match from public.invoice_matches
    where invoice_id = p_invoice_id;
  if v_match.invoice_id is null or v_match.status <> 'confirmed'
     or v_match.resolution <> 'under_accepted' then
    perform public.refuse('DKI06', '{"reason": "not_part_paid"}'::jsonb, 'no partially paid match to write off');
  end if;
  if v_match.writeoff_at is not null then
    perform public.refuse('DKI06', '{"reason": "given_up"}'::jsonb, 'remainder already cancelled');
  end if;
  if public.invoice_still_due_cents(p_invoice_id) <= 0 then
    raise exception 'nothing is due on this invoice' using errcode = 'DKI06';
  end if;
  if exists (select 1 from public.events
              where type = 'invoice_writeoff' and status = 'pending'
                and (payload->>'invoice_id')::uuid = p_invoice_id) then
    perform public.refuse('DKI06', '{"reason": "asked"}'::jsonb, 'write-off already requested');
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status)
  values (
    v_invoice.workspace_id, 'invoice_writeoff', 'submitted',
    v_actor.id, v_invoice.member_id,
    jsonb_build_object(
      'invoice_id', v_invoice.id,
      'number', v_invoice.number,
      'amount_cents', public.invoice_still_due_cents(p_invoice_id),
      'reason', left(coalesce(p_reason, ''), 300)
    ),
    'pending'
  )
  returning id into v_id;
  return v_id;
end;
$function$;

-- Keeps what may still be collected at the moment the rest is given up, so the books write off that and nothing else. A payment that
-- came in since the request was made is decided first.
-- restates 1314
create or replace function public.invoice_match_writeoff_amount()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  perform public.invoice_writeoff_waiting_refused(new.invoice_id);
  new.writeoff_cents := public.invoice_still_due_cents(new.invoice_id);
  return new;
end
$fn$;

-- A further payment that is approved still fits what was not paid.
select pg_temp.patch('public.recheck_invoice_payment_part()', array[
  array[$a$jr.amount_cents <> public.invoice_still_due_cents(jr.invoice_id)$a$,
        $a$jr.amount_cents <> (select b.to_collect + b.given_up from public.invoice_balance(jr.invoice_id) b)$a$],
  array[$a$jr.amount_cents >= public.invoice_still_due_cents(jr.invoice_id)$a$,
        $a$jr.amount_cents >= (select b.to_collect + b.given_up from public.invoice_balance(jr.invoice_id) b)$a$]]);

-- The invoices a bank movement paid: what they still owe has one rule.
select pg_temp.patch('public.bank_line_money_in(public.bank_statement_lines)', array[array[
  $a$               -- nothing is owed any more on an invoice voided, replaced by a settlement or written off
               'still_due_cents', case
                  when i.voided_at is not null or i.settled_by_invoice_id is not null
                    or exists (select 1 from public.invoice_matches m
                                where m.invoice_id = i.id and m.writeoff_at is not null) then 0
                  else greatest(public.invoice_still_due_cents(i.id), 0) end,$a$,
  $a$               'still_due_cents', public.invoice_still_due_cents(i.id),$a$]]);

-- ── 5. the reminders ─────────────────────────────────────────────────────
-- Where the reminders of an invoice stand. Any payment that waits for its approval holds them.
-- restates 1299: 14 of 85 lines change
CREATE OR REPLACE FUNCTION public.invoice_dunning_state_core(p_invoice_id uuid, p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_mat public.invoice_maturities;
  v_bal record;
  v_rules jsonb;
  v_tz text;
  v_levels int;
  v_between int;
  v_today date;
  v_foreign int;
  v_collectible int;
  v_count int;
  v_last timestamptz;
  v_hold text;
  v_level int;
  v_phase text;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKN04'; end if;
  select * into v_mat from public.invoice_maturities where invoice_id = p_invoice_id;
  select * into v_bal from public.invoice_balance(p_invoice_id);
  select coalesce(w.dunning_rules, '{}'::jsonb), coalesce(nullif(w.timezone, ''), 'UTC')
    into v_rules, v_tz from public.workspaces w where w.id = v_inv.workspace_id;
  v_levels := least(greatest(coalesce((v_rules ->> 'levels')::int, 3), 1), 9);
  v_between := least(greatest(coalesce((v_rules ->> 'between_days')::int, 14), 1), 365);
  v_today := (p_at at time zone v_tz)::date;

  -- a credit note in another currency lowers nothing here: a person looks at it first
  select count(*) into v_foreign from public.invoices c
   where c.workspace_id = v_inv.workspace_id and c.credit_of_invoice_id = v_inv.id and c.currency <> v_inv.currency
     and c.total_cents < 0 and c.voided_at is null and c.settled_by_invoice_id is null;

  -- what no confirmed payment has paid and nobody gave up: a payment that waits is in it, and holds the reminder below
  v_collectible := case when v_inv.voided_at is not null or v_inv.settled_by_invoice_id is not null then 0
                        else greatest(v_bal.total - v_bal.paid - v_bal.given_up, 0) end;

  select count(*), max(sent_at) into v_count, v_last
    from public.invoice_reminders r where r.invoice_id = p_invoice_id;

  select h.reason into v_hold from public.invoice_dunning_holds h
   where h.invoice_id = p_invoice_id and h.released_at is null;
  v_hold := coalesce(v_hold,
              case when v_foreign > 0 then 'mixed_currency'
                   when v_bal.waiting > 0 then 'pending_payment' end);

  v_phase := case
    when v_collectible = 0 then 'settled'
    when v_mat.due_on is null then 'unknown_maturity'
    when v_today < v_mat.due_on then 'pre_due'
    when v_today = v_mat.due_on then 'due_today'
    else 'overdue' end;

  v_level := case
    when v_phase <> 'overdue' or v_hold is not null or v_count >= v_levels then null
    when v_count = 0 then 1
    when v_today >= ((v_last at time zone v_tz)::date + v_between) then v_count + 1
    else null end;

  return jsonb_build_object(
    'invoice_id', v_inv.id,
    'currency', v_inv.currency,
    'total_cents', v_inv.total_cents,
    'confirmed_cents', v_bal.paid,
    'credited_cents', v_bal.credited,
    'pending_cents', v_bal.waiting,
    'written_off', exists (select 1 from public.invoice_matches m
                            where m.invoice_id = p_invoice_id and m.status = 'confirmed' and m.writeoff_at is not null),
    'collectible_cents', v_collectible,
    'due_on', v_mat.due_on,
    'maturity_basis', coalesce(v_mat.basis, 'unknown'),
    'maturity_evidence', v_mat.evidence,
    'phase', v_phase,
    'hold', v_hold,
    'reminders_sent', v_count,
    'levels', v_levels,
    'level_due', v_level,
    'days_overdue', case when v_phase = 'overdue' then v_today - v_mat.due_on end,
    'automatic_allowed', v_level is not null and v_mat.basis = 'document_term');
end $function$;

-- Records a reminder a person wrote.
-- restates 0334: the refusals name their codes
CREATE OR REPLACE FUNCTION public.record_invoice_reminder(p_invoice_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
  v_state jsonb;
  v_level int;
  v_event_id uuid;
  v_reminder_id uuid;
  v_intent_id uuid;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.id is null then perform public.refuse('DKN04', null, 'not a member'); end if;
  v_actor := public.issuing_member(v_invoice.workspace_id);
  if v_invoice.voided_at is not null then
    raise exception 'invoice is voided' using errcode = 'DKI03';
  end if;
  if v_invoice.settled_by_invoice_id is not null then
    perform public.refuse('DKI04', null, 'invoice is settled');
  end if;
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;
  -- #926: the invoice row lock makes state -> level -> insert atomic
  -- against a concurrent sweep or a second admin; the state is read
  -- AFTER the lock, so a payment or hold that arrived meanwhile wins.
  perform 1 from public.invoices where id = p_invoice_id for update;
  v_state := public.invoice_dunning_state_core(p_invoice_id, now());
  if (v_state ->> 'collectible_cents')::int = 0 then
    perform public.refuse('DKI06', '{"reason": "nothing_due"}'::jsonb, 'nothing is outstanding on this invoice');
  end if;
  if v_state ->> 'hold' in ('dispute', 'identity_error', 'insolvency', 'other', 'mixed_currency', 'pending_payment') then
    perform public.refuse('DKI06', jsonb_build_object('reason', 'held', 'hold', v_state ->> 'hold'), 'this invoice is on hold');
  end if;
  v_level := least((v_state ->> 'reminders_sent')::int + 1, (v_state ->> 'levels')::int);
  insert into public.invoice_reminders
    (workspace_id, invoice_id, by_name, automatic, level)
  values (v_invoice.workspace_id, p_invoice_id, v_actor_name, false, v_level)
  returning id into v_reminder_id;
  insert into public.reminder_intents
    (workspace_id, invoice_id, reminder_id, level, origin, status, collectible_cents, currency)
  values (v_invoice.workspace_id, p_invoice_id, v_reminder_id, v_level, 'manual',
          'declared_delivered', (v_state ->> 'collectible_cents')::int, v_invoice.currency)
  returning id into v_intent_id;
  insert into public.reminder_attempts (workspace_id, intent_id, channel, outcome, detail)
  values (v_invoice.workspace_id, v_intent_id, 'share', 'declared_delivered',
          'the sender confirmed the share sheet completed; not a receipt');
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values
    (v_invoice.workspace_id, 'invoice_reminder', 'created', v_actor.id,
     v_invoice.member_id,
     jsonb_build_object(
       'invoice_id', v_invoice.id,
       'number', v_invoice.number,
       'level', v_level,
       'levels', (v_state ->> 'levels')::int,
       'amount_cents', (v_state ->> 'collectible_cents')::int,
       'currency', v_invoice.currency,
       'issued_at', v_invoice.issued_at,
       'due_on', v_state -> 'due_on',
       'phase', v_state ->> 'phase',
       'days_overdue', v_state -> 'days_overdue',
       'intent_id', v_intent_id,
       'automatic', false),
     'applied')
  returning id into v_event_id;
  perform public.reminder_queue_push(v_intent_id, v_event_id);
  -- The share declaration is the stronger statement; a push outcome does
  -- not overwrite it.
  update public.reminder_intents set status = 'declared_delivered' where id = v_intent_id;
end;
$function$;

-- A reminder by e-mail obeys the same holds.
select pg_temp.patch('public.begin_reminder_email_v1(uuid,uuid,integer,text,uuid)', array[array[
  $a$'other', 'mixed_currency')$a$, $a$'other', 'mixed_currency', 'pending_payment')$a$]]);

-- The rights of the functions stated again stay as they were; nobody without an account calls any of them.
revoke execute on function public.invoice_settled_cents(uuid) from public, anon;
revoke execute on function public.request_invoice_writeoff(uuid, text) from public, anon;
revoke execute on function public.record_invoice_reminder(uuid) from public, anon;
revoke execute on function public.invoice_still_due_cents(uuid) from public, anon;
revoke execute on function public.kpi_open_receivables(uuid, text, text) from public, anon;
revoke execute on function public.customer_order_payment(customer_orders) from public, anon;
revoke execute on function public.quote_deposit_json(uuid) from public, anon;
revoke execute on function public.order_deposits_json(customer_orders) from public, anon;
revoke execute on function public.order_deposit_unpaid_refused(customer_orders) from public, anon;
revoke execute on function public.invoice_match_writeoff_amount() from public, anon;
revoke execute on function public.invoice_dunning_state_core(uuid, timestamp with time zone) from public, anon;

select public.set_deskilo_schema_version(1516);
