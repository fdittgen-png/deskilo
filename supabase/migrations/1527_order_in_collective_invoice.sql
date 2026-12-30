-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more key, collective, in the payment of an order and in a deposit, only where there is such an invoice; the others stay as they are)
--
-- A customer pays several invoices with one collective invoice. No payment is ever matched to an invoice that was taken into another
-- one, so whoever asked that invoice alone read "unpaid" for good. What became of it is now read from the invoice that collects its
-- money, by the order, its deposits, the documents and the figures of a project. No record is rewritten.

create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;

-- ── 1. where the money of one invoice stands ─────────────────────────────
-- Of an invoice that no other one took: its own balance, in the words the order says. Of one that was taken into a collective invoice:
-- the state of the invoice that collects the money, with the amounts of the invoice itself. A part payment is not divided among the
-- invoices in it: divided is then false, the whole amount stays open, and nobody may show it as what is left to pay.
-- The way is followed to its end; an invoice met before ends it, so a circle cannot loop.
create function public.invoice_standing(p_invoice_id uuid)
returns table (collector_id uuid, collector_number text, collector_member_id uuid, state text, paid bigint, open bigint,
               given_up bigint, divided boolean)
language sql stable security definer set search_path = public as $fn$
  with recursive way(id, next, step, seen) as (
    select i.id, i.settled_by_invoice_id, 0, array[i.id] from public.invoices i where i.id = p_invoice_id
    union all
    select n.id, n.settled_by_invoice_id, w.step + 1, w.seen || n.id
      from way w join public.invoices n on n.id = w.next
     where n.id <> all (w.seen)
  ), collecting as (
    select c.id, c.number, c.member_id, c.voided_at is not null as voided, w.step > 0 as other,
           b.total, b.paid, b.credited, b.given_up, greatest(b.total - b.paid - b.given_up, 0) as open
      from (select * from way order by step desc limit 1) w
      join public.invoices c on c.id = w.id
     cross join lateral public.invoice_balance(c.id) b
  ), said as (
    select c.*, case when c.voided then 'void'
                     when c.open > 0 then case when c.paid > 0 then 'partly' else 'unpaid' end
                     when c.credited > 0 and c.total <= 0 then 'credited'
                     -- given up is a word of its own: such an invoice was never paid, and nothing is asked for it any more
                     when c.given_up > 0 then 'given_up' else 'paid' end as state
      from collecting c
  )
  select case when s.other then s.id end, case when s.other then s.number end, case when s.other then s.member_id end, s.state,
         case when s.voided then 0
              -- an overpayment pays what is owed, no more
              when not s.other then greatest(least(s.paid, s.total), 0)
              when s.state = 'paid' then o.total else 0 end::bigint,
         case when s.voided then 0 when not s.other then s.open
              when s.state in ('unpaid', 'partly') then o.total else 0 end::bigint,
         case when not s.other then s.given_up when s.state = 'given_up' then o.total else 0 end::bigint,
         not s.other or s.state not in ('partly', 'given_up') or (s.state = 'given_up' and s.paid <= 0)
    from said s cross join lateral public.invoice_balance(p_invoice_id) o
$fn$;
revoke execute on function public.invoice_standing(uuid) from public, anon, authenticated;

-- The collective invoice that took the invoice, as a page names it: null for one that stands alone. Whoever may not open the
-- collective invoice reads that there is one, without its number and without a way to it.
create function public.invoice_collective_json(p_invoice_id uuid) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('invoice_id', case when r.may then s.collector_id end, 'number', case when r.may then s.collector_number end,
                            'divided', s.divided)
    from public.invoice_standing(p_invoice_id) s
   cross join lateral (select public.may_view_member_finances(s.collector_member_id) as may) r
   where s.collector_id is not null
$fn$;
revoke execute on function public.invoice_collective_json(uuid) from public, anon, authenticated;

-- ── 2. the order ─────────────────────────────────────────────────────────
-- restates 1517
create or replace function public.customer_order_payment(o public.customer_orders) returns jsonb
language sql stable set search_path = public as $fn$
  select coalesce((
    -- the state follows the invoice that collects the money, the amounts are those of the order's own invoice
    select jsonb_build_object(
             'state', s.state, 'invoice_id', i.invoice_id, 'paid_minor', s.paid, 'open_minor', s.open, 'given_up_minor', s.given_up)
             || jsonb_strip_nulls(jsonb_build_object('collective', public.invoice_collective_json(i.invoice_id)))
      from public.customer_order_invoicings i
     cross join lateral public.invoice_standing(i.invoice_id) s
     where i.order_id = o.id),
    jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0, 'open_minor', 0, 'given_up_minor', 0))
  || (select jsonb_build_object(
               'advance_minor', coalesce(sum(a.left_minor), 0),
               -- one that counts and has no credit yet awaits its confirmation
               'advance_pending_minor', coalesce(sum(a.counted_minor) filter (where a.payment_id is null), 0),
               'advances', coalesce(jsonb_agg(jsonb_build_object('payment_id', a.payment_id, 'left_minor', a.left_minor)
                                              order by a.recorded_at, a.payment_id)
                                    filter (where a.left_minor > 0), '[]'::jsonb))
        from public.customer_order_advances(o) a) || public.order_deposits_json(o);
$fn$;
revoke execute on function public.customer_order_payment(public.customer_orders) from public, anon;

-- Money for an order whose invoice was taken into a collective invoice is recorded there: the refusal names that invoice. The code
-- is the one an app of before knows for an order that has its invoice.
select pg_temp.patch('public.order_payment_refused(public.customer_orders,bigint)', array[array[
  $a$  if p_order.status <> 'confirmed' or$a$,
  $n$  if exists (select 1 from public.customer_order_invoicings i cross join lateral public.invoice_standing(i.invoice_id) s
              where i.order_id = p_order.id and s.collector_id is not null) then
    perform public.refuse('DKQ03', (select jsonb_build_object('reason', 'collected') || public.invoice_collective_json(i.invoice_id)
                                      from public.customer_order_invoicings i where i.order_id = p_order.id),
      'the invoice of this order is in a collective invoice: record the payment there');
  end if;
  if p_order.status <> 'confirmed' or$n$]]);

-- ── 3. the deposits of an order ──────────────────────────────────────────
-- restates 1517
create or replace function public.order_deposit_unpaid_refused(p_order public.customer_orders) returns void
language plpgsql stable security definer set search_path = public as $fn$
declare
  v record;
begin
  -- a deposit in a collective invoice is unpaid until that one is paid: the number is the one the money is recorded on
  select coalesce(s.collector_number, i.number) as number, x.due, public.invoice_collective_json(i.id) as collective into v
    from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d join public.invoices i on i.id = d.invoice_id
   cross join lateral public.invoice_standing(i.id) s
   cross join lateral (select case when s.collector_id is null then public.invoice_still_due_cents(i.id) else s.open end as due) x
   where x.due > 0 -- a rest that was given up holds nothing
   order by d.asked_at limit 1;
  if v.number is not null then
    perform public.refuse('DKQ23', jsonb_strip_nulls(jsonb_build_object('number', v.number, 'due_minor', v.due, 'collective', v.collective)),
      'a deposit of this order is unpaid');
  end if;
end
$fn$;
revoke execute on function public.order_deposit_unpaid_refused(public.customer_orders) from public, anon;

select pg_temp.patch('public.order_deposits_json(public.customer_orders)', array[
  array[$a$'due_minor', greatest(b.total - b.paid - b.given_up, 0), 'given_up_minor', b.given_up,$a$,
        $n$'due_minor', b.open, 'given_up_minor', b.given_up,$n$],
  array[$a$'asked_on', (d.asked_at at time zone w.timezone)::date) order by$a$,
        $n$'asked_on', (d.asked_at at time zone w.timezone)::date) || jsonb_strip_nulls(jsonb_build_object('collective', public.invoice_collective_json(i.id))) order by$n$],
  array[$a$cross join lateral public.invoice_balance(i.id) b$a$, $n$cross join lateral public.invoice_standing(i.id) b$n$]]);

select pg_temp.patch('public.quote_deposit_json(uuid)', array[
  array[$a$'due_minor', s.due, 'given_up_minor', b.given_up,$a$,
        $n$'due_minor', s.due, 'given_up_minor', n.given_up,$n$],
  array[$a$then (p.paid_at at time zone w.timezone)::date end)$a$,
        $n$then (p.paid_at at time zone w.timezone)::date end) || jsonb_strip_nulls(jsonb_build_object('collective', public.invoice_collective_json(i.id)))$n$],
  array[$a$when s.due <= 0 and b.given_up > 0 then 'given_up'$a$, $n$when s.due <= 0 and n.given_up > 0 then 'given_up'$n$],
  array[$a$when s.due < d.amount_minor - c.credited then$a$, $n$when s.due < d.amount_minor - c.credited or n.state = 'partly' then$n$],
  array[$a$when s.due <= 0 and b.given_up = 0 then$a$, $n$when s.due <= 0 and n.given_up = 0 then$n$],
  -- what waits and what was paid is read on the invoice that collects the money
  array[$a$    cross join lateral public.invoice_balance(i.id) b$a$,
        $n$    cross join lateral public.invoice_standing(i.id) n
    cross join lateral (select coalesce(n.collector_id, i.id) as id) f
    cross join lateral public.invoice_balance(f.id) b$n$],
  array[$a$(select greatest(b.total - b.paid - b.given_up, 0)::bigint as due)$a$, $n$(select n.open as due)$n$],
  array[$a$jsonb_build_object('invoice_id', i.id))) as awaiting$a$, $n$jsonb_build_object('invoice_id', f.id))) as awaiting$n$],
  array[$a$where m.invoice_id = i.id and m.status$a$, $n$where m.invoice_id = f.id and m.status$n$],
  array[$a$where y.invoice_id = i.id and e.status$a$, $n$where y.invoice_id = f.id and e.status$n$]]);

-- the final invoice takes a deposit off once its money is here, also where a collective invoice brought it
select pg_temp.patch('public.standalone_invoice_deposit_lines(public.standalone_invoice_drafts,jsonb,text)', array[array[
  $a$(select b.total > b.paid + b.given_up from public.invoice_balance(v_d.invoice_id) b)$a$,
  $n$(select b.open > 0 from public.invoice_standing(v_d.invoice_id) b)$n$],
  -- the collective invoice and its payment are held with the deposit's own: undone at the same moment, it is seen here or waits
  array[$a$   where i.id in (select d.invoice_id from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d) order by i.id for update;$a$,
        $n$   where i.id in (select x.id from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d
                   cross join lateral public.invoice_standing(d.invoice_id) s
                   cross join lateral unnest(array[d.invoice_id, s.collector_id]) x(id)) order by i.id for update;$n$],
  array[$a$   where x.invoice_id in (select d.invoice_id from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d) order by x.invoice_id for update;$a$,
        $n$   where x.invoice_id in (select c.id from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d
                          cross join lateral public.invoice_standing(d.invoice_id) s
                          cross join lateral unnest(array[d.invoice_id, s.collector_id]) c(id)) order by x.invoice_id for update;$n$]]);
-- a deposit made from a payment that was undone since waits for its money: in a collective invoice too, or it counted twice
select pg_temp.patch('public.customer_order_prepaid_minor(public.customer_orders)', array[array[
  $a$(select public.invoice_still_due_cents(d.invoice_id) from$a$,
  $n$(select coalesce((select s.open from public.invoice_standing(d.invoice_id) s where s.collector_id is not null),
                                 public.invoice_still_due_cents(d.invoice_id)) from$n$]]);

-- ── 4. projects and their contribution ───────────────────────────────────
-- An invoice in a collective one is a sale as before: the collective invoice names no project, so without this the sale was gone.
select pg_temp.patch('public.project_documents(uuid,uuid)', array[
  array[$a$case when i.voided_at is not null then 'void' when b.total-b.paid-b.given_up>0 then case when b.paid>0 then 'partly' else 'unpaid' end
     when b.credited>0 and b.total<=0 then 'credited' when b.given_up>0 then 'given_up' else 'paid' end,i.order_id$a$, $n$b.state,i.order_id$n$],
  array[$a$cross join lateral public.invoice_balance(i.id) b$a$, $n$cross join lateral public.invoice_standing(i.id) b$n$]]);
select pg_temp.patch('public.project_overview(uuid,uuid)', array[
  array[$a$(select b.to_collect+b.given_up from public.invoice_balance(i.id) b) due,i.voided_at is null and i.settled_by_invoice_id is null and$a$,
        $n$case when i.settled_by_invoice_id is null then (select b.to_collect+b.given_up from public.invoice_balance(i.id) b)
     else (select b.open+b.given_up from public.invoice_standing(i.id) b) end due,i.voided_at is null and$n$]]);
select pg_temp.patch('public.kpi_project_margin(uuid,text,text)', array[
  array[$a$-- a voided or replaced invoice was no sale: neither it nor its credit notes count$a$,
        $n$-- a voided invoice was no sale: neither it nor its credit notes count. One in a collective invoice stays the project's sale$n$],
  array[$a$       and i.voided_at is null and i.settled_by_invoice_id is null
$a$, $n$       and i.voided_at is null
$n$]]);

-- ── 5. a payment on an invoice that was taken ────────────────────────────
-- the refusal says which invoice takes the money
select pg_temp.patch('public.match_invoice_part(public.members,uuid,uuid,text,text,integer,uuid)', array[array[
  $a$when 'settled' then raise exception 'invoice is settled' using errcode = 'DKI04';$a$,
  $n$when 'settled' then
      perform public.refuse('DKI04', '{"reason": "settled"}'::jsonb || public.invoice_collective_json(p_invoice_id), 'invoice is settled');$n$]]);

-- the way of an item to its invoice: taken into a collective one it owes what it owed until that one is paid
select pg_temp.patch('public.stock_trace_step(uuid,public.stock_movements)', array[array[
  $a$'still_due_cents', public.invoice_still_due_cents(i.id),$a$,
  $n$'still_due_cents', case when i.settled_by_invoice_id is null then public.invoice_still_due_cents(i.id)
                                   else (select s.open from public.invoice_standing(i.id) s) end,$n$]]);

-- ── 6. what is overdue and unpaid in a business ───────────────────────────
-- The debt of the invoices in a collective one is asked for with the collective invoice: it counts, they do not count again. Until
-- now it was left out as if it were a second sale, so its debt was missing from both figures.
select pg_temp.patch('public.kpi_overdue_receivables(uuid,text,text)', array[array[
  $a$i.kind <> 'settlement' and i.total_cents > 0$a$, $n$i.settled_by_invoice_id is null and i.total_cents > 0$n$]]);
select pg_temp.patch('public.my_businesses_summary_v1()', array[array[
  $a$i.kind <> 'settlement' and i.total_cents > 0$a$, $n$i.settled_by_invoice_id is null and i.total_cents > 0$n$]]);

select public.set_deskilo_schema_version(1527);
