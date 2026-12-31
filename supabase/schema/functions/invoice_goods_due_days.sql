-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_due_days(p_lines jsonb, p_snapshot jsonb, p_issued date, p_credit boolean)
 RETURNS TABLE(due_on date, gross bigint, net bigint, goods bigint, unsaid bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER ROWS 1
 SET search_path TO 'public'
AS $function$
  with lines_of as materialized (
    -- materials of work abroad are part of that work
    select l, coalesce(l ->> 'vat_category', '') = 'K' as in_union from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) l
     where not public.invoice_line_abroad(l)
  ), last_day as (
    -- the last day the goods name themselves is that of goods without one; the day of goods sold inside the Union is theirs alone
    select coalesce(nullif(max(g.due_on), '-infinity'), p_issued) as d
      from public.vat_goods_due((select jsonb_agg(x.l) from lines_of x where not x.in_union), '-infinity', false) g
  )
  select g.due_on, sum(g.gross_cents)::bigint, sum(g.net_cents)::bigint, coalesce(sum(g.net_cents) filter (where k.sold = 'goods'), 0)::bigint,
         coalesce(sum(g.net_cents) filter (where k.sold not in ('goods', 'service')), 0)::bigint
    from lines_of x cross join last_day
    cross join lateral public.vat_goods_due(jsonb_build_array(x.l), case when p_credit then p_issued else last_day.d end, p_credit) g
    cross join lateral (select coalesce(public.sold_line_kind(x.l), 'general') as sold) k
   where x.in_union or coalesce(p_snapshot ->> 'vat_exigibility_goods' = 'delivery', false)
   group by 1;
$function$
