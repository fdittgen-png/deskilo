-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one function restated with the same parameters and result; nothing stored changes)
--
-- #3637 (v3, studio S8, second slice) -- a shared room in the free times. A room linked to a place (a seat, desk, office
-- or level that members also book) is taken while a booking of that place, or of a place above or below it, meets the
-- occupied range [start - before, end + after). The booking already refused such a room where the session is written
-- (session_shared_room_guard, DKO15) and went on to the next room; now session_free_times_core, the one calculation
-- every surface reads, asks the same question, so a free time is offered only when a room of the service's kind is free
-- in both engines. Same booking states (reserved, checked in), same overlap of the booked period with the occupied
-- range, same place rule (places_meet) as the guard: the search never offers a time the booking would refuse for it.
-- A cancelled or ended place booking takes nothing. The booking itself is unchanged: it still catches DKO15 for the
-- race between the search and the write.

-- ── the free times ──────────────────────────────────────────────────────────────────────────────────────────────────
-- The free times of [service] on [day] (the business's calendar day), for [practitioner] or, null, every practitioner who
-- gives it; [rank] is the practitioner's place in the fixed order. Read by the free times a person sees and by the booking.
-- restates 1176: 13 of 108 lines change
create or replace function public.session_free_times_core(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid,
                                                          p_day date)
returns table (practitioner_id uuid, starts_at timestamptz, ends_at timestamptz, rank int)
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_t record;
  v_service public.services;
  v_zone text;
  v_rules jsonb;
  v_earliest timestamptz;
  v_latest timestamptz;
  v_rank int := 0;
  p record;
  h record;
  v_open tstzmultirange;
  v_shut tstzmultirange;
  v_from timestamptz;
  v_to timestamptz;
  v_span tstzrange;
  v_wall timestamp;
  w record;
  v_end timestamptz;
  v_occ tstzrange;
begin
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null or p_day is null
     or exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = p_day) then
    return;
  end if;
  select * into v_service from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id;
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = p_workspace_id;
  v_rules := public.session_booking_rules(p_workspace_id, p_service_id);
  v_earliest := now() + make_interval(mins => (v_rules ->> 'closes_minutes')::int);
  v_latest := now() + make_interval(days => (v_rules ->> 'opens_days')::int);
  for p in
    select sp.id
      from public.session_practitioners sp
      join public.session_practitioner_services ps on ps.practitioner_id = sp.id and ps.service_id = p_service_id
     where sp.workspace_id = p_workspace_id and sp.retired_at is null
       and (p_practitioner_id is null or sp.id = p_practitioner_id)
     order by lower(sp.display_name), sp.id
  loop
    v_rank := v_rank + 1;
    v_open := '{}';
    v_shut := '{}';
    -- the day's hours: the weekly pattern and the dated exceptions; what is not available is taken out of what is
    for h in
      select x.starts, x.ends, x.available from public.session_practitioner_hours x
       where x.workspace_id = p_workspace_id and x.practitioner_id = p.id
         and (x.on_date = p_day or x.weekday = extract(isodow from p_day)::int)
    loop
      v_from := (public.session_wall_instant(p_day, h.starts, v_zone, 'earlier')).instant;
      v_to := (public.session_wall_instant(p_day, h.ends, v_zone, 'later')).instant;
      if v_from < v_to then
        if h.available then
          v_open := v_open + tstzmultirange(tstzrange(v_from, v_to, '[)'));
        else
          v_shut := v_shut + tstzmultirange(tstzrange(v_from, v_to, '[)'));
        end if;
      end if;
    end loop;
    v_open := v_open - v_shut;
    for v_span in select u from unnest(v_open) u order by lower(u) loop
      -- on the step from the span's start, in wall time: a skipped wall time is not offered, a repeated one once
      v_wall := lower(v_span) at time zone v_zone;
      loop
        select * into w from public.session_wall_instant(v_wall::date, v_wall::time, v_zone, 'earlier');
        v_end := w.instant + make_interval(mins => v_t.duration_minutes);
        exit when v_end > upper(v_span) or v_wall::date > p_day;
        if w.note is distinct from 'gap' and w.instant >= lower(v_span)
           and w.instant >= v_earliest and w.instant <= v_latest then
          v_occ := tstzrange(w.instant - make_interval(mins => v_t.buffer_before),
                             v_end + make_interval(mins => v_t.buffer_after), '[)');
          if not exists (select 1 from public.sessions o
                          where o.workspace_id = p_workspace_id and o.practitioner_id = p.id
                            and public.session_state_occupies(o.state) and o.occupied && v_occ)
             and (coalesce(v_service.delivery, 'on_site') = 'online'
                  or exists (select 1 from public.session_rooms r
                              where r.workspace_id = p_workspace_id and r.retired_at is null
                                and (v_service.room_kind is null or lower(btrim(r.kind)) = lower(btrim(v_service.room_kind)))
                                and not exists (select 1 from public.sessions o
                                                 where o.workspace_id = p_workspace_id and o.room_id = r.id
                                                   and public.session_state_occupies(o.state) and o.occupied && v_occ)
                                -- a shared room: no booking of its place, or of a place above or below it, meets the range
                                and (r.place_id is null
                                     or not exists (select 1 from public.reservations b
                                                     where b.workspace_id = p_workspace_id
                                                       and b.status in ('reserved', 'checked_in')
                                                       and tstzrange(b.starts_at, b.ends_at) && v_occ
                                                       and public.places_meet(
                                                             case when b.seat_id is not null then 'seat'
                                                                  when b.desk_id is not null then 'desk'
                                                                  when b.office_id is not null then 'office' else 'level' end,
                                                             coalesce(b.seat_id, b.desk_id, b.office_id, b.level_id),
                                                             r.place_kind, r.place_id))))) then
            practitioner_id := p.id;
            starts_at := w.instant;
            ends_at := v_end;
            rank := v_rank;
            return next;
          end if;
        end if;
        v_wall := v_wall + make_interval(mins => v_t.step);
      end loop;
    end loop;
  end loop;
end;
$fn$;
revoke execute on function public.session_free_times_core(uuid, uuid, uuid, date) from public, anon, authenticated;

select public.set_deskilo_schema_version(1182);
