-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_public_workspace_profile(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_code text;
begin
 perform public.mcp_require_native(); if auth.uid() is null then raise exception 'not authenticated'; end if;
 perform public.public_network_require('workspace.profile.request');
 if not exists(select 1 from public.public_workspace_cards where workspace_id=p_workspace) then raise exception 'workspace not published'; end if;
 select invite_code into strict v_code from public.workspaces where id=p_workspace;
 perform public.join_workspace(v_code);
end;
$function$
