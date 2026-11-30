-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_cycle_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if auth.uid() is null then
    raise exception 'not allowed to manage the cycle counts' using errcode = 'DKN01';
  end if;
  v_me := public.stock_ops_actor(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'stockCycleCounts') then
    raise exception 'cycle counts are off in this business' using errcode = 'DKG01';
  end if;
  return v_me;
end;
$function$
