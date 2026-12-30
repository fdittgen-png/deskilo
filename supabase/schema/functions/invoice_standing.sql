-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_standing(p_invoice_id uuid)
 RETURNS TABLE(collector_id uuid, collector_number text, collector_member_id uuid, state text, paid bigint, open bigint, given_up bigint, divided boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive way(id, next, step, seen) as (
    select i.id, i.settled_by_invoice_id, 0, array[i.id] from public.invoices i where i.id = p_invoice_id
    union all
    select n.id, n.settled_by_invoice_id, w.step + 1, w.seen || n.id
      from way w join public.invoices n on n.id = w.next
     where n.id <> all (w.seen)
  ), collecting as (
    select c.id, c.number, c.member_id, c.voided_at is not null as voided, w.step > 0 as other,
           c.kind = 'settlement' and c.total_cents <= 0 and exists (
             select 1 from public.events e where e.workspace_id = c.workspace_id and e.type = 'invoice_payment'
                and e.payload ->> 'kind' = 'settlement' and e.payload ->> 'invoice_id' = c.id::text and e.status in ('pending', 'rejected')) as unapproved,
           b.total, b.paid, b.credited, b.given_up, greatest(b.total - b.paid - b.given_up, 0) as open
      from (select * from way order by step desc limit 1) w
      join public.invoices c on c.id = w.id
     cross join lateral public.invoice_balance(c.id) b
  ), said as (
    select c.*, case when c.voided then 'void'
                     when c.open > 0 then case when c.paid > 0 then 'partly' else 'unpaid' end
                     when c.unapproved then 'unpaid'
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
$function$
