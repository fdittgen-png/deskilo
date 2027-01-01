-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one key more in the roster of a session; an app of the last release does not read it)
--
-- The roster of a session says who waits for a place, and for whom a freed one is held and until when. Until now it named the people
-- with a place only: whoever does not use the app heard nothing of an offer, and the desk could not see that it had to call them.
-- Who may read the roster is unchanged, and what an assistant reads of it too.

-- restates 1097: its one answer carries `waiting` beside what session_roster_core() says
create or replace function public.session_roster_v1(p_workspace_id uuid, p_session_id uuid)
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
$function$;
revoke execute on function public.session_roster_v1(uuid, uuid) from public, anon;
grant execute on function public.session_roster_v1(uuid, uuid) to authenticated;
comment on function public.session_roster_v1(uuid, uuid) is
  'The people of a session with their places, and who waits for one: first whoever a freed place is held for, then the line. For whoever may read the roster, never an assistant.';

select public.set_deskilo_schema_version(1593);
