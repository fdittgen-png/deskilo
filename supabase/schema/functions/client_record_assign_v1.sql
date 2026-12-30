-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_assign_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_assignee_member_id uuid, p_ended boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(jsonb_build_array(p_member_id, p_assignee_member_id, coalesce(p_ended, false))::text);
  v_done jsonb;
  v_id uuid;
begin
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_assign', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id))
     or not exists (select 1 from public.members a where a.workspace_id = p_workspace_id and a.id = p_assignee_member_id
                                                      and a.status = 'active' and a.user_id is not null) then
    raise exception 'an assignment names a customer and an active member of the business' using errcode = 'DKO01',
      detail = 'assignee';
  end if;
  select a.id into v_id from public.client_record_assignments a
   where a.workspace_id = p_workspace_id and a.member_id = p_member_id and a.assignee_member_id = p_assignee_member_id
     and a.ended_at is null for update;
  if coalesce(p_ended, false) then
    update public.client_record_assignments set ended_at = public.business_now(p_workspace_id), ended_by_member_id = v_me where id = v_id;
  elsif v_id is null then
    insert into public.client_record_assignments (workspace_id, member_id, assignee_member_id, assigned_by_member_id)
    values (p_workspace_id, p_member_id, p_assignee_member_id, v_me) returning id into v_id;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_assign', v_digest,
                               jsonb_build_object('id', v_id, 'ended', coalesce(p_ended, false)));
end;
$function$
