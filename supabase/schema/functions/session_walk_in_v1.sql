-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_walk_in_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_member_id uuid DEFAULT NULL::uuid, p_client jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_member uuid;
  v_b public.session_bookings;
  v_in jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'checkInSessions') then
    perform public.refuse('DKN01', null, 'checking people in is not allowed');
  end if;
  if p_request_id is null or not exists (select 1 from public.sessions s
                                           where s.workspace_id = p_workspace_id and s.id = p_session_id) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'walk_in',
    md5(concat_ws('|', auth.uid(), p_session_id, coalesce(p_member_id::text, 'new'), p_client ->> 'first_name',
                  p_client ->> 'last_name')));
  if v_done is not null then
    return v_done;
  end if;
  -- a person already in the session is checked in on their own place, never booked twice; anyone else is a client
  -- the caller may book for, or a new one
  if p_member_id is not null and exists (
       select 1 from public.session_bookings b
        where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.member_id = p_member_id
          and b.state in ('booked', 'held', 'attended', 'no_show')) then
    v_member := p_member_id;
  else
    v_member := public.session_client_of(p_workspace_id, p_member_id, p_client);
  end if;
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.member_id = v_member
     and b.state in ('booked', 'held', 'attended', 'no_show');
  if v_b.id is null then
    v_b := public.session_book_core(p_workspace_id, p_session_id, v_member, false, true);
  end if;
  v_in := public.session_check_in_core(p_workspace_id, md5(p_request_id::text || ':in')::uuid, v_b.id, 'roster');
  return public.session_request_end(p_workspace_id, p_request_id, (v_in - 'replayed') || jsonb_build_object(
    'member_id', v_member,
    'person', (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                 from public.members m where m.id = v_member),
    'replayed', false));
end;
$function$
