-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.clear_readiness_acknowledgement(p_workspace_id uuid, p_section text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace takes a section back'
      using errcode = '42501';
  end if;
  delete from public.readiness_acknowledgements
   where installation_id = public.installation_id() and workspace_id = p_workspace_id
     and user_id = auth.uid() and section = p_section;
  return found;
end;
$function$
