-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_rooms_place_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
