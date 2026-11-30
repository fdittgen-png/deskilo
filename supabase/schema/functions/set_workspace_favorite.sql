-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_favorite(p_workspace uuid, p_on boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  perform public.workspace_feedback_check(p_workspace);
  if coalesce(p_on, true) then
    insert into public.workspace_favorites (user_id, workspace_id) values (auth.uid(), p_workspace)
    on conflict (user_id, workspace_id) do nothing;
  else
    delete from public.workspace_favorites where user_id = auth.uid() and workspace_id = p_workspace;
  end if;
  return public.workspace_feedback_summary(p_workspace);
end;
$function$
