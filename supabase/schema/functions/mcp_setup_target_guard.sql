-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_setup_target_guard(p_workspace_id uuid, p_args jsonb, p_allowed text[])
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'setupGuide') then
    raise exception 'the setup guide is off in this workspace' using errcode = '42501';
  end if;
  perform public.mcp_setup_arguments(p_args, p_allowed);
end;
$function$
