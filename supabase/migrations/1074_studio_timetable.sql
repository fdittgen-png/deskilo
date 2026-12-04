-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three new tables; five nullable columns on sessions with their key; the commands that write them; one job; nothing stored
--  changes)
--
-- #3631 (v3, studio S2) -- the timetable: weekly entries that make the sessions of the coming weeks, and the exceptions on a
-- date.
--   * session_timetable_entries: a service given by a practitioner in a room (none for an online service) on a weekday at a
--     local time, for its duration, with its buffers and capacity, from a date and until one (or open), and the rule for the
--     days the clock changes (dst_policy). A course is an entry of a course series: it makes as many sessions as the series
--     holds. Each edit raises its revision.
--   * session_timetable_exceptions: one per entry and recurrence date -- cancelled, moved (to a local date and time) or
--     re-staffed (another practitioner and/or room; a moved one may be re-staffed too).
--   * sessions carry the occurrence key (entry_id, recurrence_date, occurrence_index), unique: a session made by the
--     timetable keeps its id when it is moved, re-staffed or remade; entry_revision says which revision made it, wall_note
--     whether its wall time fell in a clock change (gap or fold). Appointments (S8) have no key.
--   * session_settings: how many weeks ahead the sessions are made (session_weeks_ahead gives the product default).
--   * session_generate(entry, until) makes the entry's sessions up to a date, under the entry's lock: closure days (public
--     holidays are closure days, 0218) make nothing, the weekdays a place may be booked do not apply (a Saturday class is
--     legal). It inserts or updates only the sessions nobody booked and nobody else moved on; one booked that the entry would
--     change is kept as it is and returned as affected. A practitioner or room already taken refuses the whole run (DKO02,
--     the hint names the day).
--   * session_entry_save and session_exception_save: whoever manages the services, while the sessions are on; the revision
--     read is sent back, the whole window is remade in the same transaction. A room linked to a seat waits for the
--     shared-room guard; moving or cancelling booked sessions waits for the notices of S3.
--   * the job deskilo-sessions-ahead makes every live entry's sessions ahead, hourly.
--   * Concurrency: a run and every edit of one entry take the same advisory lock (session_entry:<id>) and the occurrence key
--     is unique with ON CONFLICT DO NOTHING, so two runs of one window, or a run beside an edit, give one session per
--     occurrence, made from one revision.
-- Refusals: DKO01 a timetable row breaks a rule (the detail names it); DKN01 not_allowed whoever does not manage the services;
-- DKO02 a practitioner or a room is already occupied
-- (hint: the local day); DKO05 the entry changed since it was read (detail: the current revision); DKO06 moving or
-- cancelling a booked session waits for the notices; DKN01 the feature is off.

-- ── the setting ────────────────────────────────────────────────────────────────────────────────────────
create table public.session_settings (
  workspace_id uuid primary key references public.workspaces (id) on delete cascade,
  generate_weeks_ahead int not null check (generate_weeks_ahead between 1 and 52)
);
select public.ensure_system_columns('session_settings');

-- how many weeks ahead a business's sessions are made: its setting, else the product's
create or replace function public.session_weeks_ahead(p_workspace_id uuid)
returns int language sql stable set search_path = public as $fn$
  select coalesce((select s.generate_weeks_ahead from public.session_settings s where s.workspace_id = p_workspace_id), 8)
$fn$;
revoke execute on function public.session_weeks_ahead(uuid) from public, anon;
grant execute on function public.session_weeks_ahead(uuid) to authenticated;

-- ── the entries and their exceptions ───────────────────────────────────────────────────────────────────
create table public.session_timetable_entries (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  service_id uuid not null,
  practitioner_id uuid not null,
  room_id uuid,
  course_series_id uuid,
  weekday int not null check (weekday between 1 and 7),
  starts_local time not null,
  duration_minutes int not null check (duration_minutes between 5 and 1440),
  buffer_before_minutes int not null default 0 check (buffer_before_minutes between 0 and 240),
  buffer_after_minutes int not null default 0 check (buffer_after_minutes between 0 and 240),
  capacity int not null check (capacity between 1 and 1000),
  valid_from date not null,
  valid_until date,
  -- a wall time the clock skips or repeats takes the offset before the change (earlier) or after it (later)
  dst_policy text not null default 'earlier' check (dst_policy in ('earlier', 'later')),
  retired_at timestamptz,
  revision int not null default 1 check (revision >= 1),
  -- the last time the job could not make this entry's sessions ahead, and why (sqlstate and detail); null once it could
  ahead_failure text check (char_length(ahead_failure) <= 200),
  ahead_failed_at timestamptz,
  check ((ahead_failure is null) = (ahead_failed_at is null)),
  check (valid_until is null or valid_until >= valid_from),
  check (valid_from >= date '2000-01-01'),
  unique (workspace_id, id),
  foreign key (workspace_id, service_id) references public.services (workspace_id, id),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id),
  foreign key (workspace_id, room_id) references public.session_rooms (workspace_id, id),
  foreign key (workspace_id, course_series_id) references public.session_course_series (workspace_id, id)
);
select public.ensure_system_columns('session_timetable_entries');

create table public.session_timetable_exceptions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  entry_id uuid not null,
  recurrence_date date not null,
  kind text not null check (kind in ('cancelled', 'moved', 'restaffed')),
  moved_to_date date,
  moved_to_time time,
  practitioner_id uuid,
  room_id uuid,
  check ((kind = 'moved') = (moved_to_date is not null and moved_to_time is not null)),
  check (kind <> 'moved' or (moved_to_date is not null and moved_to_time is not null)),
  check (kind <> 'cancelled' or (practitioner_id is null and room_id is null)),
  check (kind <> 'restaffed' or practitioner_id is not null or room_id is not null),
  unique (workspace_id, entry_id, recurrence_date),
  foreign key (workspace_id, entry_id) references public.session_timetable_entries (workspace_id, id) on delete cascade,
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id),
  foreign key (workspace_id, room_id) references public.session_rooms (workspace_id, id)
);
select public.ensure_system_columns('session_timetable_exceptions');

-- ── the occurrence key on sessions ─────────────────────────────────────────────────────────────────────
-- audience: all row readers (whoever reads a session reads which entry, date and revision made it)
alter table public.sessions
  add column entry_id uuid,
  add column recurrence_date date,
  add column occurrence_index int check (occurrence_index >= 0),
  add column entry_revision int,
  add column wall_note text check (wall_note in ('gap', 'fold')),
  add constraint sessions_occurrence_key_whole
    check ((entry_id is null) = (recurrence_date is null) and (entry_id is null) = (occurrence_index is null)
           and (entry_id is null) = (entry_revision is null)),
  add constraint sessions_timetable_origin check (entry_id is null or origin = 'timetable'),
  add constraint sessions_entry_fk foreign key (workspace_id, entry_id)
    references public.session_timetable_entries (workspace_id, id);
create unique index sessions_occurrence_key on public.sessions (entry_id, recurrence_date, occurrence_index)
  where entry_id is not null;
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that sessions has new columns
alter function public.system_columns_stamp() cost 100;

-- ── a wall time in the business's zone ─────────────────────────────────────────────────────────────────
-- The instant of a local day and time in a zone. A time the clock skips (gap) or repeats (fold) is resolved by the policy:
-- earlier = the offset in force before the change, later = the one after it; the note says which case it was.
create or replace function public.session_wall_instant(
  p_day date, p_time time, p_zone text, p_policy text, out instant timestamptz, out note text)
language plpgsql stable set search_path = '' as $fn$
declare
  v_local timestamp := p_day + p_time;
  v_guess timestamptz := v_local at time zone 'UTC';
  v_before interval := ((v_guess - make_interval(days => 1)) at time zone p_zone) - ((v_guess - make_interval(days => 1)) at time zone 'UTC');
  v_after interval := ((v_guess + make_interval(days => 1)) at time zone p_zone) - ((v_guess + make_interval(days => 1)) at time zone 'UTC');
  v_a timestamptz := (v_local - v_before) at time zone 'UTC';
  v_b timestamptz := (v_local - v_after) at time zone 'UTC';
  v_a_holds boolean := (v_a at time zone p_zone) = v_local;
  v_b_holds boolean := (v_b at time zone p_zone) = v_local;
begin
  if v_before = v_after or (v_a_holds and not v_b_holds) then
    instant := v_a;
  elsif v_b_holds and not v_a_holds then
    instant := v_b;
  elsif v_a_holds and v_b_holds then
    -- the wall time happens twice
    note := 'fold';
    instant := case when p_policy = 'earlier' then v_a else v_b end;
  else
    -- the wall time does not happen
    note := 'gap';
    instant := case when p_policy = 'earlier' then v_a else v_b end;
  end if;
  if note is null and not ((instant at time zone p_zone) = v_local) then
    instant := v_local at time zone p_zone;
  end if;
end;
$fn$;
revoke execute on function public.session_wall_instant(date, time, text, text) from public, anon;
grant execute on function public.session_wall_instant(date, time, text, text) to authenticated;

-- ── making the sessions of an entry ────────────────────────────────────────────────────────────────────
-- the states a timetable run may still change: a session it made and nobody moved on (held, completed, expired stay)
create or replace function public.session_generate(p_entry_id uuid, p_until date)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  e public.session_timetable_entries;
  v_zone text;
  v_today date;
  v_day date;
  v_count int := 0;
  v_cap int;
  v_seen date[] := array[]::date[];
  x public.session_timetable_exceptions;
  v_on date;
  v_at time;
  v_practitioner uuid;
  v_room uuid;
  v_closed boolean;
  w record;
  s public.sessions;
  v_booked boolean;
  v_made int := 0;
  v_changed int := 0;
  v_cancelled int := 0;
  v_affected uuid[] := array[]::uuid[];
  v_detail text;
  v_start date;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
  select * into e from public.session_timetable_entries t where t.id = p_entry_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = e.workspace_id;
  v_today := (now() at time zone v_zone)::date;
  if e.course_series_id is not null then
    select cs.occurrences into v_cap from public.session_course_series cs where cs.id = e.course_series_id;
  end if;

  if e.retired_at is null then
    -- the first recurrence date to look at: today for a weekly entry (the past is left as it is), the first day for a course,
    -- whose sessions are counted from it (at most as many as its series holds, so the walk stays short)
    v_start := case when v_cap is null then greatest(e.valid_from, v_today) else e.valid_from end;
    v_day := v_start + ((e.weekday - extract(isodow from v_start)::int + 7) % 7);
    while v_day <= least(coalesce(e.valid_until, p_until), p_until) loop
      v_closed := exists (select 1 from public.closure_days c where c.workspace_id = e.workspace_id and c.day = v_day);
      if not v_closed then
        v_count := v_count + 1;
      end if;
      exit when v_cap is not null and v_count > v_cap;
      if v_day >= v_today then
        v_seen := v_seen || v_day;
        select * into x from public.session_timetable_exceptions t
         where t.entry_id = e.id and t.recurrence_date = v_day;
        select * into s from public.sessions t where t.entry_id = e.id and t.recurrence_date = v_day and t.occurrence_index = 0;
        v_booked := s.id is not null and exists (
          select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled');
        v_on := coalesce(x.moved_to_date, v_day);
        v_at := coalesce(x.moved_to_time, e.starts_local);
        if v_on <> v_day then
          v_closed := exists (select 1 from public.closure_days c where c.workspace_id = e.workspace_id and c.day = v_on);
        end if;

        if v_closed or x.kind = 'cancelled' then
          if s.id is not null and s.state = 'scheduled' then
            if v_booked then
              v_affected := v_affected || s.id;
            else
              update public.sessions set state = 'cancelled',
                     state_reason = case when v_closed then 'closed' else 'exception' end
               where id = s.id;
              v_cancelled := v_cancelled + 1;
            end if;
          end if;
        else
          v_practitioner := coalesce(x.practitioner_id, e.practitioner_id);
          v_room := coalesce(x.room_id, e.room_id);
          -- whatever wrote the entry or its exception, a room shared with the places waits for the shared-room guard
          if exists (select 1 from public.session_rooms r where r.id = v_room and r.seat_id is not null) then
            raise exception 'a room shared with the places waits for the shared-room guard' using errcode = 'DKO01',
                  detail = 'shared_room_pending', hint = v_on::text;
          end if;
          select * into w from public.session_wall_instant(v_on, v_at, v_zone, e.dst_policy);
          begin
            if s.id is null then
              insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at,
                                           ends_at, buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin,
                                           state, entry_id, recurrence_date, occurrence_index, entry_revision, wall_note)
              values (e.workspace_id, e.service_id, v_practitioner, v_room, e.course_series_id, w.instant,
                      w.instant + make_interval(mins => e.duration_minutes), e.buffer_before_minutes, e.buffer_after_minutes,
                      tstzrange(w.instant, w.instant, '[)'), e.capacity, 'timetable', 'scheduled', e.id, v_day, 0, e.revision,
                      w.note)
              on conflict (entry_id, recurrence_date, occurrence_index) where entry_id is not null do nothing;
              v_made := v_made + 1;
            elsif s.state = 'scheduled' or (s.state = 'cancelled' and s.state_reason in ('closed', 'exception', 'entry_changed'))
            then
              if s.starts_at is distinct from w.instant
                 or s.ends_at is distinct from w.instant + make_interval(mins => e.duration_minutes)
                 or s.practitioner_id is distinct from v_practitioner or s.room_id is distinct from v_room
                 or s.service_id is distinct from e.service_id or s.capacity is distinct from e.capacity
                 or s.buffer_before_minutes is distinct from e.buffer_before_minutes
                 or s.buffer_after_minutes is distinct from e.buffer_after_minutes or s.state <> 'scheduled' then
                if v_booked then
                  v_affected := v_affected || s.id;
                else
                  update public.sessions
                     set service_id = e.service_id, practitioner_id = v_practitioner, room_id = v_room,
                         starts_at = w.instant, ends_at = w.instant + make_interval(mins => e.duration_minutes),
                         buffer_before_minutes = e.buffer_before_minutes, buffer_after_minutes = e.buffer_after_minutes,
                         capacity = e.capacity, state = 'scheduled', state_reason = null, entry_revision = e.revision,
                         wall_note = w.note, revision = revision + 1
                   where id = s.id;
                  v_changed := v_changed + 1;
                end if;
              end if;
            end if;
          exception when sqlstate 'DKO02' then
            get stacked diagnostics v_detail = pg_exception_detail;
            raise exception '% is already taken on %', case v_detail when 'room_taken' then 'the room' else 'the practitioner' end,
                  v_on using errcode = 'DKO02', detail = v_detail, hint = v_on::text;
          end;
        end if;
      end if;
      v_day := v_day + 7;
    end loop;
  end if;

  -- the entry's later sessions it no longer makes (retired, shortened, moved to another weekday, a course already whole)
  for s in
    select * from public.sessions t
     where t.entry_id = e.id and t.recurrence_date >= v_today and t.recurrence_date <= p_until
       and t.state = 'scheduled' and not (t.recurrence_date = any (v_seen))
  loop
    if exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled') then
      v_affected := v_affected || s.id;
    else
      update public.sessions set state = 'cancelled', state_reason = 'entry_changed' where id = s.id;
      v_cancelled := v_cancelled + 1;
    end if;
  end loop;

  return jsonb_build_object('made', v_made, 'changed', v_changed, 'cancelled', v_cancelled,
                            'affected', to_jsonb(v_affected));
end;
$fn$;
revoke execute on function public.session_generate(uuid, date) from public, anon, authenticated;

-- the last day a business's sessions are made up to
create or replace function public.session_horizon(p_workspace_id uuid)
returns date language sql stable set search_path = public as $fn$
  select (now() at time zone w.timezone)::date + 7 * public.session_weeks_ahead(p_workspace_id)
    from public.workspaces w where w.id = p_workspace_id
$fn$;
revoke execute on function public.session_horizon(uuid) from public, anon;
grant execute on function public.session_horizon(uuid) to authenticated;

-- who may write the timetable: whoever manages the services, while the sessions are on
create or replace function public.session_timetable_guard(p_workspace_id uuid)
returns void language plpgsql stable set search_path = public as $fn$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'the timetable is written by whoever manages the services' using errcode = 'DKN01', detail = 'not_allowed';
  end if;
  if not public.feature_effective(p_workspace_id, 'sessions') then
    raise exception 'the sessions are off' using errcode = 'DKN01';
  end if;
end;
$fn$;
revoke execute on function public.session_timetable_guard(uuid) from public, anon, authenticated;

-- an entry, new (p_entry_id null) or changed from the revision read; its sessions are remade in the same transaction.
-- p_booked says what becomes of booked sessions the change touches: keep (always), move or cancel (after S3's notices).
create or replace function public.session_entry_save(
  p_workspace_id uuid, p_entry_id uuid, p_expected_revision int, p_entry jsonb, p_booked text default 'keep')
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  e public.session_timetable_entries;
  v_service public.services;
  v_result jsonb;
begin
  perform public.session_timetable_guard(p_workspace_id);
  if coalesce(p_booked, 'keep') <> 'keep' then
    raise exception 'moving or cancelling booked sessions comes with their notices' using errcode = 'DKO06';
  end if;
  if p_entry_id is not null then
    perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
    select * into e from public.session_timetable_entries t where t.id = p_entry_id and t.workspace_id = p_workspace_id;
    if e.id is null then
      raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
    end if;
    if e.revision is distinct from p_expected_revision then
      raise exception 'the entry changed since it was read' using errcode = 'DKO05', detail = e.revision::text;
    end if;
  end if;
  select * into v_service from public.services s
   where s.id = (p_entry ->> 'service_id')::uuid and s.workspace_id = p_workspace_id;
  if v_service.id is null or v_service.offered_as is null then
    raise exception 'a timetable entry is of a service offered as a session' using errcode = 'DKO01',
          detail = 'service_not_offered';
  end if;
  if v_service.offered_as = 'appointment' then
    raise exception 'an appointment is found in free time, not on the timetable' using errcode = 'DKO01',
          detail = 'appointment_not_timetabled';
  end if;
  if (p_entry ->> 'course_series_id') is null and v_service.offered_as = 'course' then
    raise exception 'a course is timetabled as its series' using errcode = 'DKO01', detail = 'course_series_required';
  end if;
  if exists (select 1 from public.session_rooms r
              where r.id = (p_entry ->> 'room_id')::uuid and r.workspace_id = p_workspace_id and r.seat_id is not null) then
    raise exception 'a room shared with the places waits for the shared-room guard' using errcode = 'DKO01',
          detail = 'shared_room_pending';
  end if;

  if p_entry_id is null then
    insert into public.session_timetable_entries (workspace_id, service_id, practitioner_id, room_id, course_series_id, weekday,
      starts_local, duration_minutes, buffer_before_minutes, buffer_after_minutes, capacity, valid_from, valid_until, dst_policy)
    values (p_workspace_id, v_service.id, (p_entry ->> 'practitioner_id')::uuid, (p_entry ->> 'room_id')::uuid,
      (p_entry ->> 'course_series_id')::uuid, (p_entry ->> 'weekday')::int, (p_entry ->> 'starts_local')::time,
      coalesce((p_entry ->> 'duration_minutes')::int, v_service.duration_minutes),
      coalesce((p_entry ->> 'buffer_before_minutes')::int, 0), coalesce((p_entry ->> 'buffer_after_minutes')::int, 0),
      coalesce((p_entry ->> 'capacity')::int, v_service.usual_capacity), (p_entry ->> 'valid_from')::date,
      (p_entry ->> 'valid_until')::date, coalesce(p_entry ->> 'dst_policy', 'earlier'))
    returning * into e;
  else
    update public.session_timetable_entries
       set service_id = v_service.id,
           practitioner_id = (p_entry ->> 'practitioner_id')::uuid,
           room_id = (p_entry ->> 'room_id')::uuid,
           course_series_id = (p_entry ->> 'course_series_id')::uuid,
           weekday = (p_entry ->> 'weekday')::int,
           starts_local = (p_entry ->> 'starts_local')::time,
           duration_minutes = coalesce((p_entry ->> 'duration_minutes')::int, v_service.duration_minutes),
           buffer_before_minutes = coalesce((p_entry ->> 'buffer_before_minutes')::int, 0),
           buffer_after_minutes = coalesce((p_entry ->> 'buffer_after_minutes')::int, 0),
           capacity = coalesce((p_entry ->> 'capacity')::int, v_service.usual_capacity),
           valid_from = (p_entry ->> 'valid_from')::date,
           valid_until = (p_entry ->> 'valid_until')::date,
           dst_policy = coalesce(p_entry ->> 'dst_policy', 'earlier'),
           retired_at = case when coalesce((p_entry ->> 'retired')::boolean, false) then coalesce(retired_at, now()) end,
           revision = revision + 1
     where id = p_entry_id
    returning * into e;
  end if;

  v_result := public.session_generate(e.id, public.session_horizon(p_workspace_id));
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'sessions', v_result);
end;
$fn$;
revoke execute on function public.session_entry_save(uuid, uuid, int, jsonb, text) from public, anon;
grant execute on function public.session_entry_save(uuid, uuid, int, jsonb, text) to authenticated;

-- an exception on one recurrence date of an entry (p_change null takes it away); the entry's revision rises and its sessions
-- are remade in the same transaction
create or replace function public.session_exception_save(
  p_workspace_id uuid, p_entry_id uuid, p_expected_revision int, p_recurrence_date date, p_change jsonb,
  p_booked text default 'keep')
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  e public.session_timetable_entries;
  v_kind text := p_change ->> 'kind';
  v_result jsonb;
begin
  perform public.session_timetable_guard(p_workspace_id);
  if coalesce(p_booked, 'keep') <> 'keep' then
    raise exception 'moving or cancelling booked sessions comes with their notices' using errcode = 'DKO06';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
  select * into e from public.session_timetable_entries t where t.id = p_entry_id and t.workspace_id = p_workspace_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  if e.revision is distinct from p_expected_revision then
    raise exception 'the entry changed since it was read' using errcode = 'DKO05', detail = e.revision::text;
  end if;
  if extract(isodow from p_recurrence_date)::int <> e.weekday or p_recurrence_date < e.valid_from
     or (e.valid_until is not null and p_recurrence_date > e.valid_until) then
    raise exception 'the entry has no session that day' using errcode = 'DKO01', detail = 'not_a_recurrence';
  end if;
  if v_kind = 'moved' and exists (select 1 from public.closure_days c
                                   where c.workspace_id = p_workspace_id and c.day = (p_change ->> 'moved_to_date')::date) then
    raise exception 'the business is closed that day' using errcode = 'DKO01', detail = 'closed_day';
  end if;
  if (p_change ->> 'room_id') is not null and exists (
       select 1 from public.session_rooms r
        where r.id = (p_change ->> 'room_id')::uuid and r.workspace_id = p_workspace_id and r.seat_id is not null) then
    raise exception 'a room shared with the places waits for the shared-room guard' using errcode = 'DKO01',
          detail = 'shared_room_pending';
  end if;

  if p_change is null then
    delete from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
  else
    insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind, moved_to_date,
                                                     moved_to_time, practitioner_id, room_id)
    values (p_workspace_id, e.id, p_recurrence_date, v_kind, (p_change ->> 'moved_to_date')::date,
            (p_change ->> 'moved_to_time')::time, (p_change ->> 'practitioner_id')::uuid, (p_change ->> 'room_id')::uuid)
    on conflict (workspace_id, entry_id, recurrence_date) do update
      set kind = excluded.kind, moved_to_date = excluded.moved_to_date, moved_to_time = excluded.moved_to_time,
          practitioner_id = excluded.practitioner_id, room_id = excluded.room_id;
  end if;
  update public.session_timetable_entries set revision = revision + 1 where id = e.id returning * into e;

  v_result := public.session_generate(e.id, public.session_horizon(p_workspace_id));
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'sessions', v_result);
end;
$fn$;
revoke execute on function public.session_exception_save(uuid, uuid, int, date, jsonb, text) from public, anon;
grant execute on function public.session_exception_save(uuid, uuid, int, date, jsonb, text) to authenticated;

-- every live entry of every business with the sessions on, made ahead. Each entry runs in its own subtransaction: one
-- business's failing entry is recorded on the entry (ahead_failure, ahead_failed_at) and the others are made. The classes
-- caught are those a run can meet (data, integrity, access, plpgsql, resources, limits, prerequisite state, system, internal)
-- and the codes the generator raises; a cancelled or shut-down run (class 57) still stops.
create or replace function public.session_generate_ahead()
returns int language plpgsql security definer set search_path = public as $fn$
declare
  e record;
  v_done int := 0;
  v_state text;
  v_detail text;
begin
  for e in
    select t.id, t.workspace_id from public.session_timetable_entries t
     where t.retired_at is null and public.feature_effective(t.workspace_id, 'sessions')
     order by t.workspace_id, t.id
  loop
    v_state := null;
    begin
      perform public.session_generate(e.id, public.session_horizon(e.workspace_id));
      v_done := v_done + 1;
    exception
      when sqlstate 'DKO01' or sqlstate 'DKO02' or sqlstate 'DKN01' or data_exception or integrity_constraint_violation
           or syntax_error_or_access_rule_violation or plpgsql_error or insufficient_resources or program_limit_exceeded
           or object_not_in_prerequisite_state or system_error or internal_error then
        get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    end;
    update public.session_timetable_entries
       set ahead_failure = case when v_state is null then null
                                else left(v_state || coalesce(' ' || nullif(v_detail, ''), ''), 200) end,
           ahead_failed_at = case when v_state is null then null else now() end
     where id = e.id
       and (ahead_failure is not null or v_state is not null);
  end loop;
  return v_done;
end;
$fn$;
revoke execute on function public.session_generate_ahead() from public, anon, authenticated;

-- ── who reads and writes ───────────────────────────────────────────────────────────────────────────────
-- the entries and exceptions are written by the two commands only; the setting by whoever manages the services
select public.ensure_table_guards('public.session_timetable_entries', null, null);
select public.ensure_table_guards('public.session_timetable_exceptions', null, null);
select public.ensure_table_guards('public.session_settings', null, array['manageServices']);
create trigger session_settings_rules before insert or update or delete on public.session_settings
  for each row execute function public.session_model_rules();

-- ── the job ────────────────────────────────────────────────────────────────────────────────────────────
do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('deskilo-sessions-ahead')
    where exists (select 1 from cron.job where jobname = 'deskilo-sessions-ahead');
  perform cron.schedule('deskilo-sessions-ahead', '17 * * * *', $job$select public.session_generate_ahead()$job$);
exception when others then
  raise notice 'pg_cron unavailable (%): an operator runs session_generate_ahead() instead', sqlerrm;
end
$cron$;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_timetable_entries', null),
('session_timetable_exceptions', null),
('session_settings', null);
-- END EXPORT TABLE ROWS

select public.set_deskilo_schema_version(1074);
