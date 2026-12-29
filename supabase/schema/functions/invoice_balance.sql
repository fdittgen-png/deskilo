-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_balance(p_invoice_id uuid)
 RETURNS TABLE(total bigint, paid bigint, credited bigint, given_up bigint, waiting bigint, to_collect bigint, to_pay_back bigint, payout_waiting bigint, currency text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
