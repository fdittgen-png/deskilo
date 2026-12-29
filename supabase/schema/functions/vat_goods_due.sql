-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_goods_due(p_lines jsonb, p_issued date, p_credit boolean)
 RETURNS TABLE(due_on date, percent numeric, gross_cents bigint, net_cents bigint)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with goods as (
    select coalesce((l ->> 'vat_percent')::numeric, 0) as pct, (l ->> 'amount_cents')::numeric::bigint as gross,
           public.invoice_line_net_cents(l) as net,
           case when l #>> '{commercial,tax_facts,free_of_vat,day}' is not null then (l #>> '{commercial,tax_facts,free_of_vat,day}')::date
                when l #>> '{commercial,deposit,role}' is null and l #> '{commercial,charge}' is null
                then nullif(l #>> '{commercial,tax_facts,tax_point}', '')::date end as own_day
      from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) l
     where public.invoice_line_due_at_delivery(l)
  ), dated as (
    select case when p_credit then p_issued
                else coalesce(g.own_day, (select max(x.own_day) from goods x), p_issued) end as d, g.pct, g.gross, g.net
      from goods g
  )
  select d.d, d.pct, sum(d.gross)::bigint, sum(d.net)::bigint from dated d group by 1, 2 order by 1, 2 desc
$function$
