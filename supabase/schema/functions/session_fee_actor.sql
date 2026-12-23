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
begin
  perform public.command_actor(p_workspace_id, 'viewFinances', 'sessionFreelanceFees', v_refusal);
  return public.command_actor(p_workspace_id, 'managePurchases', 'purchases', v_refusal);
end;
$function$
