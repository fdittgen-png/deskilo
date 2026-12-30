-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_rights_request(p_workspace_id uuid, p_member_id uuid, p_kind text, p_details text, p_received_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_tz text;
  v_row public.rights_requests;
begin
  if not public.rights_controller(p_workspace_id) then
    raise exception 'only the space''s controller records a rights request';
  end if;
  select * into v_member from public.members
   where id = public.member_record_kept(p_member_id) and workspace_id = p_workspace_id;
  if v_member.id is null then
    raise exception 'that person is not a member of this space';
  end if;
  if p_received_at is null or p_received_at > public.business_now(p_workspace_id)
     or p_received_at < public.business_now(p_workspace_id) - interval '1 year' then
    raise exception 'a rights request is received in the past year, not in the future';
  end if;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz
    from public.workspaces w where w.id = p_workspace_id;
  insert into public.rights_requests
    (workspace_id, requester_user_id, member_id, kind, details, identity_check,
     received_at, timezone, due_on)
  values (p_workspace_id, v_member.user_id, v_member.id, p_kind,
          coalesce(btrim(p_details), ''), 'controller_verified',
          p_received_at, v_tz, public.rights_due_on(p_received_at, v_tz, 1))
  returning * into v_row;
  return to_jsonb(v_row);
end $function$
