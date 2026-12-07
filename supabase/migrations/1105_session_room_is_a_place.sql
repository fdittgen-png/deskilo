-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4690 step 1 -- a class room is a place, and a class and a booking of that place never meet.
--
-- * A class room points at exactly one seat, desk, office or level of its own business (place_kind, place_id). The old
--   seat link (session_rooms.seat_id) is copied over where its seat still exists in the same business, and is kept,
--   deprecated: the app neither writes nor reads it any more; dropping it is a later step for the owner.
-- * The shared-room guard, both ways, in the writing transaction: a class that occupies its room, buffers included
--   (owner, 6 Dec: the buffers count for bookings too), and a booking (reserved or checked in) of the room's place, or of
--   anything above or below that place, exclude each other in time.
--     - A class on such a room is refused DKO15 (room_place_booked), its hint the booked period.
--     - A booking is refused DKK37 (place_holds_class), its hint the class and its start.
--     - A room given a place while its classes meet bookings there is refused DKO15 too.
--   The two sides serialise on their own advisory locks ('room-place:' + the place), taken top-down (level, office, desk,
--   seat) as reservation_hierarchy_guard takes its own: a booking shares its place and every place above it, a class
--   takes its room's place and every place above it exclusively. Two writes at the same moment cannot both get through,
--   and bookings never wait on each other.
-- * The 'shared_room_pending' refusal leaves session_entry_save, session_exception_save and session_generate (patched
--   at asserted anchors of their live definitions). Generation skips an occurrence that meets a booking of the room's
--   place and reports it in its answer ('skipped': the dates), never double-booking.

-- ── the room's place ─────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (a room's place is read by whoever reads the room, as its name and capacity are)
alter table public.session_rooms
  add column if not exists place_kind text,
  add column if not exists place_id uuid;
alter table public.session_rooms drop constraint if exists session_rooms_place_shape;
alter table public.session_rooms add constraint session_rooms_place_shape
  check ((place_kind is null) = (place_id is null) and (place_kind is null or place_kind in ('seat', 'desk', 'office', 'level')));
comment on column public.session_rooms.seat_id is
  'deprecated by #4690: the room''s place is place_kind and place_id; no longer written or read by the app';

-- A place and every place above it, top-down (level, office, desk, seat), as the locks are taken.
create or replace function public.place_chain(p_kind text, p_id uuid)
returns table (depth int, kind text, id uuid) language sql stable set search_path = public as $fn$
  with s as (select s.id, s.desk_id from public.seats s where p_kind = 'seat' and s.id = p_id),
       d as (select d.id, d.office_id from public.desks d
              where d.id = case p_kind when 'desk' then p_id when 'seat' then (select s.desk_id from s) end),
       o as (select o.id, o.level_id from public.offices o
              where o.id = case p_kind when 'office' then p_id when 'level' then null else (select d.office_id from d) end),
       l as (select l.id from public.levels l
              where l.id = case p_kind when 'level' then p_id else (select o.level_id from o) end)
  select 1, 'level', l.id from l
  union all select 2, 'office', o.id from o
  union all select 3, 'desk', d.id from d
  union all select 4, 'seat', s.id from s
$fn$;
revoke execute on function public.place_chain(text, uuid) from public, anon, authenticated;

-- Whether a booking of [p_node_kind, p_node] and a room placed at [p_place_kind, p_place] share space: the room's place
-- is the booked place or above it, or the booked place is above the room's.
create or replace function public.places_meet(p_node_kind text, p_node uuid, p_place_kind text, p_place uuid)
returns boolean language sql stable set search_path = public as $fn$
  select exists (select 1 from public.place_chain(p_node_kind, p_node) c where c.id = p_place)
      or exists (select 1 from public.place_chain(p_place_kind, p_place) c where c.id = p_node)
$fn$;
revoke execute on function public.places_meet(text, uuid, text, uuid) from public, anon, authenticated;

-- A room's place is a place of its own business; a room given a place whose classes meet a booking there is refused.
create or replace function public.session_rooms_place_rule()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  c record;
  v_hit record;
  v_ours boolean;
begin
  if new.place_id is null then return new; end if;
  -- (a CASE inside an IF condition would end the condition at its first THEN)
  v_ours := case new.place_kind
              when 'seat' then exists (select 1 from public.seats s where s.id = new.place_id and s.workspace_id = new.workspace_id)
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
drop trigger if exists session_rooms_place on public.session_rooms;
create trigger session_rooms_place before insert or update of place_kind, place_id on public.session_rooms
  for each row execute function public.session_rooms_place_rule();

-- the old seat link, copied where its seat is still a seat of the room's own business (idempotent)
update public.session_rooms r
   set place_kind = 'seat', place_id = r.seat_id
 where r.seat_id is not null and r.place_id is null
   and exists (select 1 from public.seats s where s.id = r.seat_id and s.workspace_id = r.workspace_id);

-- ── a class meets no booking of its room's place ─────────────────────────────────────────────────────────────────────
-- Sorts after sessions_rules, which keeps `occupied` (buffers included) from the four columns it is made of.
create or replace function public.session_shared_room_guard()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_kind text;
  v_place uuid;
  c record;
  v_hit record;
begin
  if new.room_id is null or not public.session_state_occupies(new.state) then return new; end if;
  select r.place_kind, r.place_id into v_kind, v_place from public.session_rooms r where r.id = new.room_id;
  if v_place is null then return new; end if;
  for c in select * from public.place_chain(v_kind, v_place) order by depth loop
    perform pg_advisory_xact_lock(hashtextextended('room-place:' || c.id, 4690));
  end loop;
  select r.starts_at, r.ends_at into v_hit
    from public.reservations r
   where r.workspace_id = new.workspace_id and r.status in ('reserved', 'checked_in')
     and tstzrange(r.starts_at, r.ends_at) && new.occupied
     and public.places_meet(case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                                 when r.office_id is not null then 'office' else 'level' end,
                            coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id), v_kind, v_place)
   order by r.starts_at
   limit 1;
  if found then
    raise exception 'the room''s place is booked then' using errcode = 'DKO15', detail = 'room_place_booked',
          hint = jsonb_build_object('starts_at', v_hit.starts_at, 'ends_at', v_hit.ends_at)::text;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_shared_room_guard() from public, anon, authenticated;
drop trigger if exists sessions_shared_room_guard on public.sessions;
create trigger sessions_shared_room_guard
  before insert or update of room_id, starts_at, ends_at, buffer_before_minutes, buffer_after_minutes, state
  on public.sessions
  for each row execute function public.session_shared_room_guard();

-- ── a booking meets no class of a room placed there ──────────────────────────────────────────────────────────────────
-- Sorts after reservation_hierarchy_guard (its own 'resv-space:' locks first, then these).
create or replace function public.reservation_shared_room_guard()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_kind text;
  v_node uuid;
  c record;
  v_hit record;
begin
  if new.status not in ('reserved', 'checked_in') then return new; end if;
  v_kind := case when new.seat_id is not null then 'seat' when new.desk_id is not null then 'desk'
                 when new.office_id is not null then 'office' when new.level_id is not null then 'level' end;
  v_node := coalesce(new.seat_id, new.desk_id, new.office_id, new.level_id);
  if v_node is null then return new; end if;
  for c in select * from public.place_chain(v_kind, v_node) order by depth loop
    perform pg_advisory_xact_lock_shared(hashtextextended('room-place:' || c.id, 4690));
  end loop;
  select s.starts_at, coalesce(sv.name, '') as name into v_hit
    from public.sessions s
    join public.session_rooms rm on rm.id = s.room_id
    left join public.services sv on sv.id = s.service_id
   where s.workspace_id = new.workspace_id and public.session_state_occupies(s.state) and rm.place_id is not null
     and s.occupied && tstzrange(new.starts_at, new.ends_at)
     and public.places_meet(v_kind, v_node, rm.place_kind, rm.place_id)
   order by s.starts_at
   limit 1;
  if found then
    raise exception 'the place holds a class then' using errcode = 'DKK37', detail = 'place_holds_class',
          hint = jsonb_build_object('class', v_hit.name, 'starts_at', v_hit.starts_at)::text;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.reservation_shared_room_guard() from public, anon, authenticated;
drop trigger if exists reservation_shared_room_guard on public.reservations;
create trigger reservation_shared_room_guard
  before insert on public.reservations
  for each row when (new.status in ('reserved', 'checked_in'))
  execute function public.reservation_shared_room_guard();
drop trigger if exists reservation_shared_room_guard_update on public.reservations;
create trigger reservation_shared_room_guard_update
  before update of starts_at, ends_at, seat_id, desk_id, office_id, level_id, status
  on public.reservations
  for each row
  when (new.status in ('reserved', 'checked_in')
        and (old.starts_at, old.ends_at, old.seat_id, old.desk_id, old.office_id, old.level_id, old.status)
            is distinct from
            (new.starts_at, new.ends_at, new.seat_id, new.desk_id, new.office_id, new.level_id, new.status))
  execute function public.reservation_shared_room_guard();

-- ── the pending refusal goes; generation skips and reports ───────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $fn$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception 'anchor not found exactly once: %', left(p_old, 80) using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end;
$fn$;

do $patch$
declare
  v text;
begin
  v := pg_get_functiondef('public.session_entry_save(uuid,uuid,integer,jsonb,text)'::regprocedure);
  v := pg_temp.anchor_replace(v, E'\n  if exists (select 1 from public.session_rooms r\n              where r.id = (p_entry ->> ''room_id'')::uuid and r.workspace_id = p_workspace_id and r.seat_id is not null) then\n    raise exception ''a room shared with the places waits for the shared-room guard'' using errcode = ''DKO01'',\n          detail = ''shared_room_pending'';\n  end if;', '');
  execute v;

  v := pg_get_functiondef('public.session_exception_save(uuid,uuid,integer,date,jsonb,text)'::regprocedure);
  v := pg_temp.anchor_replace(v, E'\n  if (p_change ->> ''room_id'') is not null and exists (\n       select 1 from public.session_rooms r\n        where r.id = (p_change ->> ''room_id'')::uuid and r.workspace_id = p_workspace_id and r.seat_id is not null) then\n    raise exception ''a room shared with the places waits for the shared-room guard'' using errcode = ''DKO01'',\n          detail = ''shared_room_pending'';\n  end if;', '');
  execute v;

  v := pg_get_functiondef('public.session_generate(uuid,date)'::regprocedure);
  v := pg_temp.anchor_replace(v, E'\n          -- whatever wrote the entry or its exception, a room shared with the places waits for the shared-room guard\n          if exists (select 1 from public.session_rooms r where r.id = v_room and r.seat_id is not null) then\n            raise exception ''a room shared with the places waits for the shared-room guard'' using errcode = ''DKO01'',\n                  detail = ''shared_room_pending'', hint = v_on::text;\n          end if;', '');
  v := pg_temp.anchor_replace(v, E'  v_start date;\nbegin', E'  v_start date;\n  v_skipped jsonb := ''[]''::jsonb;\nbegin');
  v := pg_temp.anchor_replace(v, E'          exception when sqlstate ''DKO02'' then',
    E'          exception when sqlstate ''DKO15'' then\n'
    || E'            -- #4690 a booking holds the room''s place then: the occurrence is skipped and reported, never double-booked\n'
    || E'            v_skipped := v_skipped || jsonb_build_object(''date'', v_on, ''reason'', ''room_place_booked'');\n'
    || E'          when sqlstate ''DKO02'' then');
  v := pg_temp.anchor_replace(v, E'''affected'', to_jsonb(v_affected));', E'''affected'', to_jsonb(v_affected), ''skipped'', v_skipped);');
  execute v;
end
$patch$;

select public.set_deskilo_schema_version(1105);
