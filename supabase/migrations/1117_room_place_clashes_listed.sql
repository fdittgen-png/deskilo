-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4719 -- a class room accepts an office, a table or a level even while places in it are booked. Giving the room its
-- place is set-up, not a booking: it always saves for a place of the room's own business (never a seat, DKO01). What
-- meets the room's planned classes is read, not refused: session_room_place_clashes_v1 names each booking -- who,
-- where, when, and the class it meets -- so the owner moves or cancels the booking or the class. From then on the
-- shared-room rule holds both ways (1105, #4690): a new booking in the place during a class is refused (DKK37), and so
-- is a new class, or a class moved, over a booking in the place (DKO15).

-- restates 1112: 22 of 44 lines change (the booking check leaves the room's place rule)
create or replace function public.session_rooms_place_rule()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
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
  -- #4719 the bookings that meet the room's classes are listed by session_room_place_clashes_v1, never refused here
  return new;
end;
$fn$;
revoke execute on function public.session_rooms_place_rule() from public, anon, authenticated;

-- #4719 -- the bookings in a room's place that meet one of its planned classes: one row per booking and class it meets,
-- in the order they happen, of the places the reader may see. Read by whoever manages the services (who may give a room
-- its place).
create or replace function public.session_room_place_clashes_v1(p_workspace_id uuid, p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_kind text;
  v_place uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'reading the room''s clashes is not allowed');
  end if;
  select r.place_kind, r.place_id into v_kind, v_place
    from public.session_rooms r where r.workspace_id = p_workspace_id and r.id = p_room_id;
  if v_place is null then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'reservation_id', r.id, 'member_id', r.member_id,
             'person', coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
             'place_kind', k.kind, 'place_id', k.id,
             'place', coalesce((select x.name from public.seats x where k.kind = 'seat' and x.id = k.id),
                               (select x.name from public.desks x where k.kind = 'desk' and x.id = k.id),
                               (select x.name from public.offices x where k.kind = 'office' and x.id = k.id),
                               (select x.name from public.levels x where k.kind = 'level' and x.id = k.id), ''),
             'starts_at', r.starts_at, 'ends_at', r.ends_at,
             'session_id', s.id, 'class', coalesce(sv.name, ''), 'class_starts_at', s.starts_at)
           order by r.starts_at, s.starts_at, r.id, s.id)
      from public.sessions s
      join public.reservations r on r.workspace_id = s.workspace_id
      cross join lateral (
        select case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                    when r.office_id is not null then 'office' else 'level' end as kind,
               coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id) as id) k
      left join public.members m on m.id = r.member_id
      left join public.services sv on sv.id = s.service_id
     where s.workspace_id = p_workspace_id and s.room_id = p_room_id and public.session_state_occupies(s.state)
       and r.status in ('reserved', 'checked_in') and tstzrange(r.starts_at, r.ends_at) && s.occupied
       and k.id is not null and public.places_meet(k.kind, k.id, v_kind, v_place)
       and public.reservation_place_visible(p_workspace_id, r.member_id, r.seat_id, r.desk_id, r.office_id, r.level_id,
                                            r.removed_place_hidden)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_room_place_clashes_v1(uuid, uuid) from public, anon;
grant execute on function public.session_room_place_clashes_v1(uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1117);
