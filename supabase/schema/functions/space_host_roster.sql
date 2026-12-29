-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_host_roster(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null
     or public.business_moved_away(p_workspace)
     or not exists (select 1 from public.public_workspace_cards where workspace_id = p_workspace) then
    raise exception 'workspace not published' using errcode = '55000';
  end if;
  if not public.feature_operation_allowed(p_workspace, 'spaceInquiries', 'accept_new') then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'name', coalesce(nullif(p.display_name, ''), m.managed_name, ''),
             'role', case when m.is_owner then 'owner' else 'admin' end)
           order by m.is_owner desc, coalesce(p.display_name, ''), m.id)
      from public.members m
      left join public.profiles p on p.id = m.user_id
     where m.workspace_id = p_workspace and m.user_id is not null
       and public.inquiry_host(p_workspace, m.user_id)), '[]'::jsonb);
end;
$function$
