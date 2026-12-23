-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_tax_points(p_workspace_id uuid)
 RETURNS TABLE(purchase_id uuid, tax_point date, percent numeric, category text, net_cents bigint, deductible_cents bigint, part bigint, released boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with lines as materialized (
    select t.* from public.purchase_tax_lines(p_workspace_id) t where t.reason is null
  ), totals as (
    select l.purchase_id, sum(l.gross_cents)::numeric as gross from public.purchase_lines l
     where l.purchase_id in (select w.purchase_id from lines w where w.waits)
     group by l.purchase_id
  ), settled as (
    select x.purchase_id, x.day, t.gross,
           row_number() over w as part,
           least(sum(x.amount_cents) over w, t.gross) as upto,
           least(sum(x.amount_cents) over w - x.amount_cents, t.gross) as before
      from public.purchase_settlements(p_workspace_id) x
      join totals t on t.purchase_id = x.purchase_id and t.gross > 0
    window w as (partition by x.purchase_id order by x.recorded, x.allocation_id)
  )
  select l.purchase_id, l.day, l.percent, l.category, l.net_cents, l.deductible_cents, 1::bigint, false
    from lines l where not l.waits
  union all
  select l.purchase_id, greatest(s.day, l.day), l.percent, l.category,
         (round(l.net_cents * s.upto / s.gross) - round(l.net_cents * s.before / s.gross))::bigint,
         (round(l.deductible_cents * s.upto / s.gross) - round(l.deductible_cents * s.before / s.gross))::bigint,
         min(s.part) over (partition by l.purchase_id, greatest(s.day, l.day)), true
    from lines l join settled s on s.purchase_id = l.purchase_id
   where l.waits;
$function$
