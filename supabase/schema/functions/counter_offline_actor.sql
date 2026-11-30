-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_offline_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  v_me := public.counter_till_actor(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'counterOfflineCash') then
    raise exception 'selling offline is off in this business' using errcode = 'DKG01';
  end if;
  return v_me;
end;
$function$
