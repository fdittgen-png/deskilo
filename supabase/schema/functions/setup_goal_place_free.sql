-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_place_free(p_workspace_id uuid, p_slot integer, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_whole boolean := p_slot is null and public.level_booking_enabled(p_workspace_id);
  c record;
begin
  for c in
    with busy as (
      select r.seat_id, r.desk_id, r.office_id, r.level_id from public.reservations r
       where r.workspace_id = p_workspace_id and r.status in ('reserved', 'checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_from, p_to))
    select 'seat' as kind, s.id from public.seats s
      join public.desks d on d.id = s.desk_id join public.offices o on o.id = d.office_id
     where s.workspace_id = p_workspace_id and s.slot_minutes is not distinct from p_slot
       and public.resource_kind_enabled(p_workspace_id, s.resource_kind)
       and not ((s.blocked_from is not null or s.blocked_to is not null)
                and tstzrange(coalesce(s.blocked_from, '-infinity'), coalesce(s.blocked_to, 'infinity')) && tstzrange(p_from, p_to))
       and not exists (select 1 from busy b where b.seat_id = s.id or b.desk_id = d.id or b.office_id = o.id or b.level_id = o.level_id)
    union all
    select 'desk', d.id from public.desks d
     where v_whole and d.workspace_id = p_workspace_id and d.bookable_as_whole and not exists (select 1 from busy b where b.desk_id = d.id)
    union all
    select 'office', o.id from public.offices o
     where v_whole and o.workspace_id = p_workspace_id and o.bookable_as_whole and not exists (select 1 from busy b where b.office_id = o.id)
    union all
    select 'level', l.id from public.levels l
     where v_whole and l.workspace_id = p_workspace_id and l.bookable_as_whole and not public.level_has_conflict(l.id, p_from, p_to)
  loop
    begin
      perform public.assert_place_free(case when c.kind = 'seat' then c.id end, case when c.kind = 'desk' then c.id end,
        case when c.kind = 'office' then c.id end, p_from, p_to);
      if not exists (select 1 from public.sessions x join public.session_rooms rm on rm.id = x.room_id
                      where x.workspace_id = p_workspace_id and rm.place_id is not null and public.session_state_occupies(x.state)
                        and x.occupied && tstzrange(p_from, p_to) and public.places_meet(c.kind, c.id, rm.place_kind, rm.place_id))
         and not exists (select 1 from public.session_room_reservations x join public.session_rooms rm on rm.id = x.room_id
                          where x.workspace_id = p_workspace_id and rm.place_id is not null and x.state in ('requested', 'reserved')
                            and x.occupied && tstzrange(p_from, p_to) and public.places_meet(c.kind, c.id, rm.place_kind, rm.place_id)) then
        return true;
      end if;
    exception when sqlstate 'DKK07' or sqlstate 'DKK26' then
      null; -- this one is taken, the next one is asked
    end;
  end loop;
  return false;
end;
$function$
