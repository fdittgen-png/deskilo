-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_access(p_workspace_id uuid, p_member_id uuid, p_category text DEFAULT 'operational'::text, p_author_member_id uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() then
    return null;
  end if;
  return public.client_record_access_of(p_workspace_id, public.client_record_reader(p_workspace_id), p_member_id, p_category, p_author_member_id);
end;
$function$
