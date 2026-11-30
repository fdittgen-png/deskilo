-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_report_filters_narrow(p_higher jsonb, p_lower jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select not exists (
    select 1
      from jsonb_array_elements(coalesce(nullif(p_lower, 'null'::jsonb), '[]'::jsonb)) l
      join jsonb_array_elements(coalesce(nullif(p_higher, 'null'::jsonb), '[]'::jsonb)) h
        on h ->> 'dimension' = l ->> 'dimension'
     where l ->> 'operator' in ('eq', 'in')
       and case when h ->> 'operator' = 'neq'
                then (h ->> 'value') = any (
                       case when l ->> 'operator' = 'in' then string_to_array(l ->> 'value', ',')
                            else array[l ->> 'value'] end)
                else not (
                       case when l ->> 'operator' = 'in' then string_to_array(l ->> 'value', ',')
                            else array[l ->> 'value'] end
                       <@
                       case when h ->> 'operator' = 'in' then string_to_array(h ->> 'value', ',')
                            else array[h ->> 'value'] end) end);
$function$
