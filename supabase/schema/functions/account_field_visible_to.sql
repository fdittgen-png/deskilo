-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_field_visible_to(p_owner uuid, p_field text, p_viewer uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_owner is null or p_viewer is null then return false; end if;
  if p_owner = p_viewer then return true; end if;
  -- a block, either way, removes every field and the reachability
  if public.account_blocked_between(p_owner, p_viewer) then return false; end if;
  return public.account_field_reaches(p_owner, p_field, p_viewer);
end;
$function$
