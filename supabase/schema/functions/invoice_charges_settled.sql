-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_charges_settled(p_lines jsonb, p_deposit jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_lines @> '[{"commercial": {"charge": {"with": "goods"}}}]'::jsonb
               and (not exists (select 1 from jsonb_array_elements(p_lines) g
                                 where g #>> '{commercial,supply}' = 'goods' and not public.invoice_line_abroad(g))
                    or exists (select 1 from jsonb_array_elements(p_deposit) d
                                where d #>> '{commercial,deposit,charges}' is distinct from 'goods'))
              then (select jsonb_agg(case when l #>> '{commercial,charge,with}' = 'goods'
                                          then jsonb_set(l, '{commercial,charge,with}', '"service"') else l end order by o)
                      from jsonb_array_elements(p_lines) with ordinality t(l, o))
              else p_lines end
$function$
