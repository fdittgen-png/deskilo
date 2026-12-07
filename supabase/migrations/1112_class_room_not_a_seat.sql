-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: breaks placing a class room on a seat from apps below 1112; floor unchanged
--
-- #4690 -- a class room is an office, a table or a level of the floor plan, never a seat (the owner, 7 Dec: a class
-- needs a bureau, a table or a floor, not one chair). 1105 let a room be any place and copied the old seat link over:
--
-- * the place rule refuses a seat: DKO01 place_seat, before anything else is checked;
-- * a room that is a seat becomes the table that seat stands at, in its own business; a room whose seat is no longer
--   one of its business keeps no place. The guard is held for the move only: a class that now meets a booking of
--   another seat of that table was already planned, and the next change to the room or its classes is checked again;
-- * the place's shape allows desk, office and level only.
-- The guards (1105) and the class and room spans (1109) already walk the plan's hierarchy and need no change.

-- restates 1105
create or replace function public.session_rooms_place_rule()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  c record;
  v_hit record;
  v_ours boolean;
begin
  if new.place_id is null then return new; end if;
  if new.place_kind = 'seat' then
    raise exception 'a class room is an office, a table or a level, never a seat' using errcode = 'DKO01',
          detail = 'place_seat';
  end if;
  -- (a CASE inside an IF condition would end the condition at its first THEN)
  v_ours := case new.place_kind
              when 'desk' then exists (select 1 from public.desks d where d.id = new.place_id and d.workspace_id = new.workspace_id)
              when 'office' then exists (select 1 from public.offices o where o.id = new.place_id and o.workspace_id = new.workspace_id)
              when 'level' then exists (select 1 from public.levels l where l.id = new.place_id and l.workspace_id = new.workspace_id)
            end;
  if not coalesce(v_ours, false) then
    raise exception 'a room is a place of its own business' using errcode = 'DKO01', detail = 'place_unknown';
  end if;
  if tg_op = 'UPDATE' and (old.place_kind, old.place_id) is not distinct from (new.place_kind, new.place_id) then
    return new;
  end if;
  for c in select * from public.place_chain(new.place_kind, new.place_id) order by depth loop
    perform pg_advisory_xact_lock(hashtextextended('room-place:' || c.id, 4690));
  end loop;
  select r.starts_at, r.ends_at into v_hit
    from public.sessions s
    join public.reservations r on r.workspace_id = s.workspace_id
   where s.room_id = new.id and public.session_state_occupies(s.state)
     and r.status in ('reserved', 'checked_in') and tstzrange(r.starts_at, r.ends_at) && s.occupied
     and public.places_meet(case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                                 when r.office_id is not null then 'office' else 'level' end,
                            coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id), new.place_kind, new.place_id)
   order by r.starts_at
   limit 1;
  if found then
    raise exception 'the room''s place is booked then' using errcode = 'DKO15', detail = 'room_place_booked',
          hint = jsonb_build_object('starts_at', v_hit.starts_at, 'ends_at', v_hit.ends_at)::text;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_rooms_place_rule() from public, anon, authenticated;

-- a room that is a seat becomes that seat's table, in its own business; otherwise no place (idempotent)
alter table public.session_rooms disable trigger session_rooms_place;
update public.session_rooms r
   set place_kind = 'desk', place_id = s.desk_id
  from public.seats s
 where r.place_kind = 'seat' and s.id = r.place_id and s.workspace_id = r.workspace_id;
update public.session_rooms r
   set place_kind = null, place_id = null
 where r.place_kind = 'seat';
alter table public.session_rooms enable trigger session_rooms_place;

alter table public.session_rooms drop constraint if exists session_rooms_place_shape;
alter table public.session_rooms add constraint session_rooms_place_shape
  check ((place_kind is null) = (place_id is null) and (place_kind is null or place_kind in ('desk', 'office', 'level')));

select public.set_deskilo_schema_version(1112);
