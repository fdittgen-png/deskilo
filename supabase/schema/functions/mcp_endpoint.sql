-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_endpoint()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if not public.is_instance_operator()
     and not exists (select 1 from public.members m
                      where m.user_id = auth.uid() and m.status = 'active'
                        and public.feature_effective(m.workspace_id, 'mcpAccess')) then
    raise exception 'assistants are not offered to you on this installation';
  end if;
  return public.mcp_endpoint_resolved();
end;
$function$
