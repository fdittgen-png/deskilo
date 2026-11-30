-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_workspace_applications(p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if (p_before_at is null)<>(p_before_id is null) then raise exception 'invalid cursor'; end if;
  return coalesce((select jsonb_agg(entry order by entry.created_at desc,entry.id desc) from (
    select e.id,e.workspace_id,w.name as workspace_name,e.subject_member_id as member_id,
      coalesce(p.display_name,'') as applicant_name,application.applicant_user_id=auth.uid() as is_applicant,
      e.status,e.created_at,e.decided_at
    from public.events e join public.workspaces w on w.id=e.workspace_id
      join public.workspace_applications application on application.event_id=e.id
      left join public.profiles p on p.id=application.applicant_user_id
    where e.type='member_join'
      and (application.applicant_user_id=auth.uid()
           or e.workspace_id in (select mm.workspace_id from public.members mm
                                  where mm.user_id=auth.uid() and mm.status='active'
                                    and public.event_readable(mm.workspace_id, 'member_join', null, null))
           or exists (select 1 from public.workspace_application_messages decided
                       where decided.event_id=e.id and decided.author_user_id=auth.uid()
                         and decided.kind in ('accepted','refused')))
      and (p_before_at is null or (e.created_at,e.id)<(p_before_at,p_before_id))
    order by e.created_at desc,e.id desc limit 50
  ) entry),'[]'::jsonb);
end;
$function$
