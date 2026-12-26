-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_totals_less_deposit(p_totals jsonb, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with off as (
    select (l ->> 'vat_percent')::numeric as percent, l ->> 'vat_category' as category,
           sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::bigint as gross,
           sum((l #>> '{commercial,amounts,net_minor}')::bigint)::bigint as net
      from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]' end) l
     where l #>> '{commercial,deposit,role}' = 'deducted' group by 1, 2)
  select case when not exists (select 1 from off) then p_totals else p_totals || jsonb_build_object(
    'total_cents', (p_totals ->> 'total_cents')::bigint + (select sum(gross) from off)::bigint,
    'vat_totals', (select jsonb_agg(case when f.gross is null then x.t else x.t || jsonb_build_object(
                       'gross_cents', (x.t ->> 'gross_cents')::bigint + f.gross, 'net_cents', (x.t ->> 'net_cents')::bigint + f.net,
                       'vat_cents', (x.t ->> 'vat_cents')::bigint + f.gross - f.net) end order by x.o)
                     from jsonb_array_elements(p_totals -> 'vat_totals') with ordinality x (t, o)
                     left join off f on f.percent = (x.t ->> 'percent')::numeric and f.category = x.t ->> 'category')) end
$function$
