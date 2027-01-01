-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_roster_v1(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'viewRoster') then
    perform public.refuse('DKN01', null, 'reading the roster is not allowed');
  end if;
  return public.session_roster_core(p_workspace_id, p_session_id) || jsonb_build_object('waiting', coalesce((
    select jsonb_agg(jsonb_build_object('booking_id', b.id, 'member_id', b.member_id, 'person', public.session_person_name(m),
                                        'position', b.waiting_position, 'offered_until', b.offered_until)
                     order by b.waiting_position nulls first, b.offered_until, b.id)
      from public.session_bookings b join public.members m on m.id = b.member_id
     where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.state in ('waiting', 'offered')), '[]'::jsonb));
end;
$function$
