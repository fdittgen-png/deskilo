-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_tax_points(p_workspace_id uuid)
 RETURNS TABLE(purchase_id uuid, tax_point date, percent numeric, category text, net_cents bigint, deductible_cents bigint, part bigint, released boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz from public.workspaces w where w.id = p_workspace_id
  ), lines as materialized (
    select t.* from public.purchase_tax_lines(p_workspace_id) t where t.reason is null
  ), totals as (
    select l.purchase_id, sum(l.gross_cents)::numeric as gross from public.purchase_lines l
     where l.purchase_id in (select w.purchase_id from lines w where w.waits)
     group by l.purchase_id
  ), live as (
    select a.id, a.amount_cents, a.created_datetime, o.purchase_id as settles, a.credit_document_id,
           coalesce(p.reported_paid_on, (a.created_datetime at time zone ws.tz)::date) as day
      from ws
      join public.purchase_settlement_allocations a on a.workspace_id = p_workspace_id and a.amount_cents > 0
      join public.purchase_obligations o on o.id = a.obligation_id
      left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
     where not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
  ), settled as (
    select x.doc, x.day, t.gross,
           row_number() over w as part,
           least(sum(x.amount_cents) over w, t.gross) as upto,
           least(sum(x.amount_cents) over w - x.amount_cents, t.gross) as before
      from (select live.settles as doc, live.* from live
            union all
            select live.credit_document_id, live.* from live where live.credit_document_id is not null) x
      join totals t on t.purchase_id = x.doc and t.gross > 0
    window w as (partition by x.doc order by x.created_datetime, x.id)
  )
  select l.purchase_id, l.day, l.percent, l.category, l.net_cents, l.deductible_cents, 1::bigint, false
    from lines l where not l.waits
  union all
  select l.purchase_id, s.day, l.percent, l.category,
         (round(l.net_cents * s.upto / s.gross) - round(l.net_cents * s.before / s.gross))::bigint,
         (round(l.deductible_cents * s.upto / s.gross) - round(l.deductible_cents * s.before / s.gross))::bigint,
         min(s.part) over (partition by l.purchase_id, s.day), true
    from lines l join settled s on s.doc = l.purchase_id
   where l.waits;
$function$
