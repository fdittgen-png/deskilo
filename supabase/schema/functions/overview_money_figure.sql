-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.overview_money_figure(p_kpi text, p_from text, p_to text, p_scope jsonb, p_rows jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select public.overview_count_figure(p_kpi, p_from, p_to, p_scope, a.n) || jsonb_build_object(
    'currency', case when a.currencies = 1 then a.only_currency else p_scope ->> 'currency' end,
    'value', case when a.currencies <= 1 then a.amount::text end,
    'amounts', a.amounts)
    || case when a.currencies <= 1 then '{}'::jsonb else jsonb_build_object(
         'quality', '["unavailable"]'::jsonb, 'reasons', '["several_currencies"]'::jsonb) end
    from (select count(*) as currencies, min(r ->> 'currency') as only_currency,
                 coalesce(sum((r ->> 'amount_minor')::bigint), 0) as amount,
                 coalesce(sum((r ->> 'count')::bigint), 0)::bigint as n,
                 coalesce(jsonb_agg(r order by r ->> 'currency'), '[]'::jsonb) as amounts
            from jsonb_array_elements(coalesce(p_rows, '[]'::jsonb)) r) a
$function$
