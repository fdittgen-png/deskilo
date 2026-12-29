-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_access_ended_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- without a sign-in there is nothing to find below; an assistant does not read it for the person
  if public.mcp_is_delegated() then perform public.refuse('DKN01', null, 'sign in first'); end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'name', w.name, 'ended_at', u.ended_at) order by u.ended_at desc), '[]')
            from public.business_move_undone u join public.workspaces w on w.id = u.workspace_id
           where u.user_id = auth.uid() and u.ended_at > now() - make_interval(days => 30)
             and not exists (select 1 from public.members m where m.workspace_id = u.workspace_id and m.user_id = auth.uid() and m.status <> 'exited'));
end
$function$
