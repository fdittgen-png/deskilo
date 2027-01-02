-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_left_businesses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('workspace_id', w.id, 'name', w.name, 'environment', w.environment)
                     order by w.name collate "C", w.id)
      from public.members m join public.workspaces w on w.id = m.workspace_id
     where m.user_id = auth.uid() and m.status = 'exited' and not public.member_erased(m.id)), '[]'::jsonb);
end;
$function$
