-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_payments_standing(p_workspace_id uuid, p_payer_ids uuid[])
 RETURNS TABLE(invoice_id uuid, "position" bigint, cents bigint, paid_at timestamp with time zone, moved_money boolean, from_note boolean, payment_ledger_id uuid, from_cents bigint, to_cents bigint, received_on date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with matches as materialized (
    select m.invoice_id, m.paid_cents::bigint as paid, m.matched_at, m.payment_ledger_id
      from public.invoice_matches m
     where (p_payer_ids is null or m.invoice_id = any(p_payer_ids)) and m.workspace_id = p_workspace_id and m.status <> 'pending' and m.paid_cents <> 0
  ), recorded as materialized (
    select p.id, p.invoice_id, p.payment_ledger_id, p.amount_cents::bigint as amount, p.matched_at, p.booked_at,
           -- The first payment is booked on the day it was recorded, unless its month was closed while it waited for the
           -- approval; a later one when it was decided.
           case when p.booked_at is not null then p.matched_at
                when row_number() over (partition by p.invoice_id order by p.booked_at is not null, p.matched_at, p.id) = 1 and not w.late
                then p.matched_at else coalesce(e.decided_at, p.matched_at) end as moment,
           w.late, coalesce(e.status, '') = 'pending' as waiting
      from public.invoice_match_payments p left join public.events e on e.id = p.event_id
      cross join lateral (
        select p.booked_at is null and exists (select 1 from public.book_periods bp
                        where bp.workspace_id = p_workspace_id and bp.closed_at < e.decided_at
                          and (bp.reopened_at is null or bp.reopened_at > e.decided_at)
                          and public.book_local_day(p_workspace_id, p.matched_at) between bp.period_from and bp.period_to) as late) w
     where (p_payer_ids is null or p.invoice_id = any(p_payer_ids)) and p.workspace_id = p_workspace_id
  ), listed as (
    select r.invoice_id, r.payment_ledger_id, r.amount, m.paid, m.matched_at as match_at, r.moment, r.late, 1 as rank, r.matched_at, r.id, coalesce(r.booked_at, r.moment) as turn, r.booked_at is not null as dated
      from recorded r join matches m on m.invoice_id = r.invoice_id
     where not r.waiting and m.paid > 0
    union all
    -- What no payment explains, as on old records, comes first, on the day of the match. Without any payment the match
    -- itself names the money.
    select m.invoice_id, case when x.n = 0 then m.payment_ledger_id end, m.paid - x.sum, m.paid, m.matched_at, m.matched_at, false, 0, m.matched_at, null, m.matched_at, false
      from matches m
      cross join lateral (select count(*) as n, case when m.paid > 0 then coalesce(sum(r.amount), 0) else 0 end::bigint as sum
                            from recorded r where r.invoice_id = m.invoice_id and not r.waiting) x
     where (m.paid > 0 and m.paid > x.sum) or m.paid < 0
  ), summed as (
    select l.*, sum(l.amount) over (partition by l.invoice_id order by l.rank, l.turn, l.matched_at, l.id
                                    rows between unbounded preceding and current row)::bigint as upto
      from listed l
  ), capped as (
    select s.*, case when s.paid < 0 then 0 else least(s.paid, s.upto - s.amount) end as a, least(s.paid, s.upto) as b from summed s
  ), standing as (
    select c.*, row_number() over w as pos, count(*) over (partition by c.invoice_id) as n
      from capped c where c.b <> c.a
    window w as (partition by c.invoice_id order by c.rank, c.turn, c.matched_at, c.id)
  )
  select s.invoice_id, s.pos, s.b - s.a,
         -- the match carries the day of its last payment, so an invoice paid once keeps the day it always had
         case when s.pos = s.n and not s.late and not s.dated then s.match_at else s.moment end,
         -- A credit is money that came in before. The credit named on a payment itself is what was kept of it.
         l.category is distinct from 'adjustment'
           and not exists (select 1 from public.invoice_match_payments k
                            where k.workspace_id = p_workspace_id and k.credit_ledger_id = s.payment_ledger_id),
         exists (select 1 from public.credit_note_refunds r where r.ledger_id = s.payment_ledger_id and r.way = 'credit'),
         s.payment_ledger_id, s.a, s.b,
         -- booked on another day than the money came: that day was closed, or lay before the invoice. Under the former rule, because
         -- it waited for its approval.
         case when s.rank = 1 and case when s.dated then l.category = 'payment' and l.occurred_on <> public.book_local_day(p_workspace_id, s.moment)
                                       else public.book_local_day(p_workspace_id, s.moment) <> public.book_local_day(p_workspace_id, s.matched_at) end
              then coalesce(l.occurred_on, public.book_local_day(p_workspace_id, l.created_at)) end
    from standing s left join public.ledger_entries l on l.id = s.payment_ledger_id;
$function$
