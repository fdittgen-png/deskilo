-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.submit_rights_request(p_workspace_id uuid, p_kind text, p_details text DEFAULT ''::text, p_client_request_id uuid DEFAULT NULL::uuid)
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
  if auth.uid() is null then
    raise exception 'sign in to make a rights request, or contact the space directly';
  end if;
  -- Any membership, active or not: leaving a space does not end your
  -- rights against it. No feature flag is read.
  select * into v_member from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid()
   order by (status = 'active') desc, joined_at desc
   limit 1;
  if v_member.id is null then
    raise exception 'you have no membership in this space; contact its controller directly';
  end if;
  if p_client_request_id is not null then
    select * into v_row from public.rights_requests
     where requester_user_id = auth.uid() and client_request_id = p_client_request_id;
    if v_row.id is not null then
      return to_jsonb(v_row);
    end if;
  end if;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz
    from public.workspaces w where w.id = p_workspace_id;
  insert into public.rights_requests
    (workspace_id, requester_user_id, member_id, kind, details, identity_check,
     client_request_id, received_at, timezone, due_on)
  values (p_workspace_id, auth.uid(), v_member.id, p_kind,
          coalesce(btrim(p_details), ''), 'authenticated_session',
          p_client_request_id, public.business_now(p_workspace_id), v_tz, public.rights_due_on(public.business_now(p_workspace_id), v_tz, 1))
  returning * into v_row;
  return to_jsonb(v_row);
end $function$
