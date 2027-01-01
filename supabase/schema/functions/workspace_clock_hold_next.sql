-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_hold_next(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(current_setting('deskilo.clock_held', true), '') = '' then
    perform public.workspace_clock_hold(p_workspace_id); -- nothing is held yet, so nobody can wait for this one
  elsif not pg_try_advisory_xact_lock(hashtext(p_workspace_id::text))
     or not pg_try_advisory_xact_lock(public.business_clock_key(p_workspace_id)) then
    return false;
  end if;
  perform set_config('deskilo.clock', '', true), set_config('deskilo.clock_held', 'yes', true);
  return true;
end
$function$
