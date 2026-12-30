-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_chosen_day(p_workspace_id uuid)
 RETURNS date
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_moment timestamptz := public.business_now(p_workspace_id);
begin
  if v_moment = now() then return null; end if; -- real time: the business has no chosen date
  if auth.uid() is not null and not public.is_member_of(p_workspace_id) then return null; end if;
  return v_moment::date;
end
$function$
