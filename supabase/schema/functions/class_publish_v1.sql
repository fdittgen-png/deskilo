-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_publish_v1(p_workspace uuid, p_kind text, p_id uuid, p_value text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
  s public.sessions;
  teacher public.session_practitioners;
begin
  if not public.feature_effective(p_workspace,'sessions') then raise exception 'disabled' using errcode='DKN01'; end if;
  if p_kind='workspace' and public.has_permission(p_workspace,'workspaceSettings') then
    if p_value='on' then
      insert into public.class_public_workspaces values(p_workspace) on conflict do nothing;
    else
      delete from public.class_public_workspaces where workspace_id=p_workspace;
    end if;
  elsif p_kind='teacher' then
    select p.* into strict teacher from public.session_practitioners p join public.members m on m.id=p.member_id
      where p.workspace_id=p_workspace and p.id=p_id and m.user_id=actor and m.status='active' and p.retired_at is null for update of p;
    delete from public.class_teacher_opt_ins where practitioner_id=p_id;
    if p_value='on' then
      insert into public.class_teacher_opt_ins values(p_workspace,p_id,teacher.member_id,actor);
    end if;
  elsif p_kind='listing' then
    perform public.session_timetable_guard(p_workspace);
    select a.* into strict s from public.sessions a join public.services v on v.id=a.service_id
      where a.workspace_id=p_workspace and a.id=p_id and a.state='scheduled' and a.starts_at>public.business_now(p_workspace)
        and v.offered_as='class' for update of a;
    if p_value='registered' and not public.class_open_v1(s) then raise exception 'consent required' using errcode='DKN01'; end if;
    delete from public.class_listings where session_id=p_id;
    if p_value<>'off' then
      insert into public.class_listings values(p_workspace,p_id,s.practitioner_id,s.service_id,p_value);
    end if;
  else
    raise exception 'not permitted' using errcode='DKN01';
  end if;
end $function$
