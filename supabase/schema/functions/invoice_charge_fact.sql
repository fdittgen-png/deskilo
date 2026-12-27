-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_charge_fact(p_line jsonb, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_line ->> 'supply' = 'general' and jsonb_typeof(p_line -> 'charge') = 'object'
              then jsonb_build_object('charge', jsonb_build_object('code', coalesce(p_line #>> '{charge,code}', ''),
                     'with', case when p_line #>> '{charge,with}' is distinct from 'service'
                                   and exists (select 1 from jsonb_array_elements(p_lines) l where l ->> 'supply' = 'goods')
                                  then 'goods' else 'service' end))
              else '{}'::jsonb end
$function$
