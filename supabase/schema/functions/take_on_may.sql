-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_may(p_workspace uuid, p_kind text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.take_on_right_guard(p_workspace, p_kind);
  return true;
exception
  when sqlstate 'DKN01' or sqlstate 'DKG01' or sqlstate 'DKG11' or sqlstate 'DKU02' then return false;
end;
$function$
