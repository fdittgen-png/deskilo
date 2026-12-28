-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_rule_kept(p_answer jsonb, p_frozen jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_answer is null then null else p_answer || jsonb_build_object('lines', (
      select jsonb_agg(case when k.line is null then a.l else (a.l - 'missing') || jsonb_strip_nulls(jsonb_build_object(
               'answer', case k.mark ->> 'kind' when 'union' then 'free_union' when 'export' then 'free_export' else 'ok' end,
               'to', k.mark ->> 'to')) end order by a.i)
        from jsonb_array_elements(p_answer -> 'lines') with ordinality a (l, i)
        -- the frozen lines stand in the order of the lines they were worked out from
        left join lateral (select f.line, f.line #> '{commercial,tax_facts,free_of_vat}' mark
                             from jsonb_array_elements(p_frozen -> 'lines_input') with ordinality n (e, i)
                            cross join lateral (select p_frozen -> 'lines' -> (n.i::integer - 1) line) f
                            where n.e ->> 'line_id' = a.l ->> 'line_id' and f.line is not null limit 1) k on true))
    || coalesce((select jsonb_build_object('sale', coalesce(p_answer -> 'sale', '{}'::jsonb)
                                                   || jsonb_build_object('sender', f #> '{commercial,tax_facts,free_of_vat,sender}'))
                   from jsonb_array_elements(p_frozen -> 'lines') f
                  where f #> '{commercial,tax_facts,free_of_vat,sender}' is not null limit 1), '{}'::jsonb) end;
$function$
