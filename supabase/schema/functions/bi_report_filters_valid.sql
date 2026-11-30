-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_report_filters_valid(p jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  f jsonb;
begin
  if p is null or p = 'null'::jsonb then return true; end if;
  if jsonb_typeof(p) <> 'array' or jsonb_array_length(p) > 12 then return false; end if;
  for f in select e from jsonb_array_elements(p) e loop
    if not coalesce(
         jsonb_typeof(f) = 'object'
         and not exists (select 1 from jsonb_object_keys(f) k
                          where k not in ('dimension', 'operator', 'value'))
         and jsonb_typeof(f -> 'dimension') = 'string'
         and (f ->> 'dimension') = any (public.bi_report_dimensions())
         and (f ->> 'operator') in ('eq', 'neq', 'in')
         and jsonb_typeof(f -> 'value') = 'string'
         and char_length(f ->> 'value') <= 64, false) then
      return false;
    end if;
  end loop;
  return true;
end;
$function$
