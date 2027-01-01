-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_role_change(p_workspace_id uuid, p_target_member_id uuid, p_make_admin boolean, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_owner public.members;
  v_target public.members;
  v_id uuid;
  v_done jsonb;
begin
  if not public.is_owner_of(p_workspace_id) then
    raise exception 'only owners may change roles' using errcode = 'DKN01';
  end if;
  select * into v_owner from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid()
      and status = 'active';
  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'request_role_change',
      md5(jsonb_build_array(auth.uid(), p_target_member_id, p_make_admin)::text));
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  end if;
  select * into v_target from public.members
    where id = p_target_member_id and workspace_id = p_workspace_id
      and status = 'active';
  if v_target.id is null then raise exception 'unknown member'; end if;
  if v_target.is_owner then
    raise exception 'owners keep their admin rights';
  end if;
  if v_target.is_admin = p_make_admin then
    raise exception 'member already has that role';
  end if;
  if p_request_id is null then
    perform public.request_not_waiting(p_workspace_id, 'role_change', p_target_member_id, jsonb_build_object('make_admin', p_make_admin));
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status)
  values (
    p_workspace_id, 'role_change', 'submitted', v_owner.id,
    p_target_member_id,
    jsonb_build_object('make_admin', p_make_admin),
    'pending'
  )
  returning id into v_id;
  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id', v_id));
  end if;
  return v_id;
end;
$function$
