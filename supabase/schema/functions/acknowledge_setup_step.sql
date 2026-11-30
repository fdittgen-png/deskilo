-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.acknowledge_setup_step(p_workspace_id uuid, p_step text)
 RETURNS readiness_acknowledgements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sets a step aside'
      using errcode = '42501';
  end if;
  return public.setup_step_acknowledge(p_workspace_id, p_step);
end;
$function$
