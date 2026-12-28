-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_in_words(p_data jsonb, p_words jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  return case jsonb_typeof(p_data)
    when 'array' then coalesce((select jsonb_agg(public.configuration_in_words(e.value, p_words) order by e.ordinality)
      from jsonb_array_elements(p_data) with ordinality e), '[]'::jsonb)
    when 'object' then coalesce((select jsonb_object_agg(e.key, case
        when e.key in ('name', 'label') and jsonb_typeof(e.value) = 'string' then coalesce(p_words -> (e.value #>> '{}'), e.value)
        when jsonb_typeof(e.value) in ('object', 'array') then public.configuration_in_words(e.value, p_words)
        else e.value end) from jsonb_each(p_data) e), '{}'::jsonb)
    else p_data end;
end;
$function$
