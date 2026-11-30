-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_chain_pick(p_levels jsonb[], p_param text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  i int;
begin
  for i in 1 .. coalesce(array_length(p_levels, 1), 0) loop
    if p_levels[i] is not null and p_levels[i] -> p_param is not null and p_levels[i] -> p_param <> 'null'::jsonb then
      return p_levels[i] -> p_param;
    end if;
  end loop;
  return null;
end;
$function$
