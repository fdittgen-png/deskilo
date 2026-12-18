-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_clients_v1(p_workspace_id uuid, p_query text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_query text := btrim(coalesce(p_query, ''));
  v_me uuid;
  v_all boolean;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'checkInSessions')
             or public.has_permission(p_workspace_id, 'bookOwnAppointments')
             or public.session_books_for_anyone(p_workspace_id)) then
    perform public.refuse('DKN01', null, 'finding a client is not allowed');
  end if;
  if char_length(v_query) < 2 then
    return '[]'::jsonb;
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  -- who neither books for anyone nor sees the directory finds their own clients only
  v_all := public.session_books_for_anyone(p_workspace_id) or public.has_permission(p_workspace_id, 'viewDirectory');
  v_query := replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_');
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', c.id, 'name', c.name, 'last_with_me', c.last_with_me)
                     order by lower(c.name), c.id)
      from (select m.id, n.name,
                   (select max(s.starts_at)
                      from public.session_bookings b
                      join public.sessions s on s.id = b.session_id
                      join public.session_practitioners p on p.id = s.practitioner_id
                     where b.workspace_id = p_workspace_id and b.member_id = m.id and p.member_id = v_me
                       and s.starts_at < now() and b.state in ('booked', 'attended', 'no_show')) as last_with_me
              from public.members m
              cross join lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                                           as name) n
             where m.workspace_id = p_workspace_id and m.status = 'active' and n.name ilike '%' || v_query || '%'
               and (v_all or public.session_client_is_mine(p_workspace_id, m.id))
             order by lower(n.name), m.id
             limit 20) c), '[]'::jsonb);
end;
$function$
