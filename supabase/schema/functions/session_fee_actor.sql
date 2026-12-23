-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal constant text := 'only whoever manages the purchases and reads the finances sets the fees of teachers';
  v_me uuid := public.command_actor(p_workspace_id, 'viewFinances', 'sessionFreelanceFees', v_refusal);
begin
  if not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception '%', v_refusal using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'the feature is off' using errcode = 'DKN01';
  end if;
  return v_me;
end;
$function$
