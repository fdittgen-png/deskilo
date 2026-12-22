-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_take(p_workspace_id uuid, p_booking_id uuid, p_may_owe boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_may_owe and not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return;
  end if;
  perform public.session_entitlement_take(p_workspace_id, p_booking_id);
exception when sqlstate 'DKO03' then
  if not p_may_owe then
    raise;
  end if;
end;
$function$
