-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.small_business_turnover_v1(p_workspace_id uuid, p_year integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'viewFinances', null, 'you may not read the turnover');
  if p_year is null or p_year not between 2000 and 9998 then
    raise exception 'a year between 2000 and 9998' using errcode = 'DKN02', detail = 'year';
  end if;
  return public.small_business_turnover_of(p_workspace_id, p_year);
end;
$function$
