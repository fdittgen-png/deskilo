-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_clients_core(p_workspace_id uuid, p_query text)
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
  if char_length(v_query) < 2 then
    return '[]'::jsonb;
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  -- who neither books for anyone nor sees the directory finds their own clients only
  v_all := public.session_books_for_anyone(p_workspace_id) or public.has_permission(p_workspace_id, 'viewDirectory');
  v_query := public.fold_for_search(v_query);
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', c.id, 'name', c.name, 'last_with_me', c.last_with_me)
                     order by public.fold_for_search(c.name) collate "C", c.name collate "C", c.id)
      from (select m.id, n.name,
                   (select max(s.starts_at)
                      from public.session_bookings b
                      join public.sessions s on s.id = b.session_id
                      join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
                      join public.session_practitioners p on p.id = l.practitioner_id
                     where b.workspace_id = p_workspace_id and b.member_id = m.id and p.member_id = v_me
                       and s.starts_at < public.business_now(p_workspace_id) and b.state in ('booked', 'attended', 'no_show')) as last_with_me
              from public.members m
              cross join lateral (select public.session_person_name(m)
                                           as name) n
             where m.workspace_id = p_workspace_id and public.session_bookable(p_workspace_id, m.id) and strpos(public.fold_for_search(n.name), v_query) > 0
               and ((v_all and (m.status <> 'customer' or public.session_books_for_anyone(p_workspace_id)))
                    or public.session_client_is_mine(p_workspace_id, m.id))
             order by public.fold_for_search(n.name) collate "C", n.name collate "C", m.id
             limit 20) c), '[]'::jsonb);
end;
$function$
