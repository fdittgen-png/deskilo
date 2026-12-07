-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4690 step 1b -- each side sees the other use as occupied (1105 made a class room a place, and keeps a class and a
-- booking of that place apart). Two reads, run with their definer's rights so that who booked stays on the server:
--
-- * place_class_spans(business, from, to): for a member of the business, every class that occupies a room placed on
--   the floor plan in the window: the room's place (seat, desk, office or level), the span it occupies (buffers
--   included, as the guard counts them) and the class's name. A member already sees the classes and their names in
--   the class list; nothing about who takes part. The booking picker and the floor plan show those places, and what
--   lies above or below them, as taken by the class.
-- * room_booked_spans(business, from, to): for whoever manages the services, the spans in which each placed room's
--   place, or a place above or below it, is booked (reserved or checked in). Times only: no member, no booking, no
--   place beyond the room. The class planner shows those spans as the room being booked.
--
-- Refusals: DKN01 not_allowed (not a member, or not managing the services); DKN01 window (an empty window or one longer
-- than 62 days, a month view with room to spare).

create or replace function public.place_class_spans(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns table (place_kind text, place_id uuid, starts_at timestamptz, ends_at timestamptz, title text)
language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.is_member_of(p_workspace_id) then
    raise exception 'the classes of a business are read by its members' using errcode = 'DKN01', detail = 'not_allowed';
  end if;
  if p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    raise exception 'a window of at most 62 days' using errcode = 'DKN01', detail = 'window';
  end if;
  return query
    select rm.place_kind, rm.place_id, lower(s.occupied), upper(s.occupied), coalesce(sv.name, '')
      from public.sessions s
      join public.session_rooms rm on rm.id = s.room_id
      left join public.services sv on sv.id = s.service_id
     where s.workspace_id = p_workspace_id and rm.place_id is not null
       and public.session_state_occupies(s.state)
       and s.occupied && tstzrange(p_from, p_to)
     order by lower(s.occupied);
end;
$fn$;
revoke execute on function public.place_class_spans(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.place_class_spans(uuid, timestamptz, timestamptz) to authenticated;

create or replace function public.room_booked_spans(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns table (room_id uuid, starts_at timestamptz, ends_at timestamptz)
language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'when a room''s place is booked is read by whoever manages the services' using errcode = 'DKN01',
          detail = 'not_allowed';
  end if;
  if p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    raise exception 'a window of at most 62 days' using errcode = 'DKN01', detail = 'window';
  end if;
  return query
    select rm.id, r.starts_at, r.ends_at
      from public.session_rooms rm
      join public.reservations r on r.workspace_id = rm.workspace_id
     where rm.workspace_id = p_workspace_id and rm.place_id is not null and rm.retired_at is null
       and r.status in ('reserved', 'checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_from, p_to)
       and public.places_meet(case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                                   when r.office_id is not null then 'office' else 'level' end,
                              coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id), rm.place_kind, rm.place_id)
     order by rm.id, r.starts_at;
end;
$fn$;
revoke execute on function public.room_booked_spans(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.room_booked_spans(uuid, timestamptz, timestamptz) to authenticated;

select public.set_deskilo_schema_version(1109);
