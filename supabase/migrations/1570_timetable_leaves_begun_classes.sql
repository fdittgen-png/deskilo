-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three functions restated or patched; what an app calls keeps its parameters, the answers gain one field, "begun")
--
-- The timetable writes the classes to come.
--
--   * A class whose start is not to come any more, the one that starts this minute included, stays as it is whatever is planned: its
--     hour, teachers, room, places and price, its people and what paid for them. It keeps its place in a course, also when the
--     business closes the day afterwards.
--   * A class still to come is not moved to an hour that is over, and none is made for one.
--   * A course keeps its number of sessions: a new one whose first hour is over begins a week later, and one put on another
--     weekday gives none in a week whose session was given already.
--   * session_generate names each class that stays though the timetable says something else by now, in "begun": session_id (null
--     when none was made), date, starts_at, and reason, "has_begun" or "hour_over". That none was made is said by the first run
--     of a new entry only. Publishing a draft hands the list on, each class once and with its service_id.
--   * One date of its own (session_exception_save): a class that has begun refuses it (DKO01 class_begun), and so does a date that
--     would come to an hour that is over (DKO01 hour_over), before anything is written. Calling a date off is judged by neither: a class that has begun is called off by that one act
--     (session_generate gets its date in p_by_hand), never by a change of the timetable or a run that follows.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── the dates of an entry ─────────────────────────────────────────────────────────────────────────────────────────────
-- Writes the sessions of a timetable entry up to a day, as the entry and its exceptions stand, and says what it did with
-- each. A session that has begun stays as it is.
-- restates 1394: 60 of 291 lines change
drop function public.session_generate(uuid, date, text);
CREATE OR REPLACE FUNCTION public.session_generate(p_entry_id uuid, p_until date, p_booked text DEFAULT 'keep'::text, p_by_hand date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  v_series uuid;
  v_made int := 0;
  v_changed int := 0;
  v_cancelled int := 0;
  v_affected uuid[] := array[]::uuid[];
  v_moved uuid[] := array[]::uuid[];
  v_called_off uuid[] := array[]::uuid[];
  v_detail text;
  v_start date;
  v_skipped jsonb := '[]'::jsonb;
  v_entry_leaders jsonb;
  v_leaders jsonb;
  v_capacity int;
  v_now timestamptz;
  v_begun jsonb := '[]'::jsonb;
  v_first boolean;
  v_over timestamptz;
begin
  perform public.session_timetable_lock((select t.workspace_id from public.session_timetable_entries t where t.id = p_entry_id));
  perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
  select * into e from public.session_timetable_entries t where t.id = p_entry_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  -- the service first, then the sessions, as a change of its price takes them: a change under way is waited for and then
  -- read, and one that comes while the sessions are made waits and then finds them
  perform 1 from public.services v where v.workspace_id = e.workspace_id and v.id = e.service_id for share;
  -- everybody it may place, before the first session takes a room
  perform public.session_entries_lock(array[e.id]);
  v_entry_leaders := public.session_entry_leaders_list(e.id);
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = e.workspace_id;
  v_now := public.business_now(e.workspace_id);
  v_today := (v_now at time zone v_zone)::date;
  -- the first run of a new entry: only its answer says that today's hour is over, no later one says it again
  v_first := e.revision = 1 and not exists (select 1 from public.sessions t where t.entry_id = e.id);
  if e.course_series_id is not null then
    select cs.occurrences into v_cap from public.session_course_series cs where cs.id = e.course_series_id;
  end if;
  -- a new course whose first hour is over begins on its next date: its sessions are counted from the first it gives
  if v_first and v_cap is not null and e.retired_at is null then
    v_day := e.valid_from + ((e.weekday - extract(isodow from e.valid_from)::int + 7) % 7);
    select i.instant into v_over from public.session_wall_instant(v_day, e.starts_local, v_zone, e.dst_policy) i;
    if v_day = v_today and v_over <= v_now and (e.valid_until is null or e.valid_until >= v_day + 7) then
      v_begun := v_begun || jsonb_build_object('session_id', null, 'date', v_day, 'starts_at', v_over, 'reason', 'hour_over');
      update public.session_timetable_entries set valid_from = v_day + 7 where id = e.id returning * into e;
    end if;
  end if;

  -- the sessions of a course are locked first and by their start, as booking the course locks them: neither waits for the other
  -- while it holds what the other needs
  perform 1 from public.sessions t
   where t.workspace_id = e.workspace_id and t.state = 'scheduled' and t.starts_at > public.business_now(e.workspace_id)
     and ((t.entry_id = e.id and t.course_series_id is not null) or t.course_series_id = e.course_series_id)
   order by t.starts_at, t.id for update;
  -- a course ends after its sessions and the closed days it steps over; the loop below stops at its last session
  p_until := greatest(p_until,
    (select max(t.recurrence_date) from public.sessions t where t.entry_id = e.id and t.state = 'scheduled'),
    case when v_cap is not null then e.valid_from + 7 * (v_cap + (select count(*)::int from public.closure_days c
      where c.workspace_id = e.workspace_id and c.day >= e.valid_from)) end);
  if e.retired_at is null then
    -- the first recurrence date to look at: today for a weekly entry (the past is left as it is), the first day for a course,
    -- whose sessions are counted from it (at most as many as its series holds, so the walk stays short)
    v_start := case when v_cap is null then greatest(e.valid_from, v_today) else e.valid_from end;
    v_day := v_start + ((e.weekday - extract(isodow from v_start)::int + 7) % 7);
    while v_day <= least(coalesce(e.valid_until, p_until), p_until) loop
      v_closed := exists (select 1 from public.closure_days c where c.workspace_id = e.workspace_id and c.day = v_day);
      -- a session given before the day was closed is one of the course
      if not v_closed or exists (select 1 from public.sessions t
           where t.entry_id = e.id and t.recurrence_date = v_day and t.occurrence_index = 0 and t.starts_at <= v_now
             and t.state not in ('cancelled', 'expired')) then
        v_count := v_count + 1;
      end if;
      exit when v_cap is not null and v_count > v_cap;
      -- a course gives one session a week of its own: none beside the one given before it came to this weekday
      if v_day >= v_today and not (v_cap is not null and exists (select 1 from public.sessions t
           where t.entry_id = e.id and t.occurrence_index = 0 and t.recurrence_date >= e.valid_from and t.recurrence_date <> v_day
             and (t.recurrence_date - e.valid_from) / 7 = (v_day - e.valid_from) / 7 and t.starts_at <= v_now
             and t.state not in ('cancelled', 'expired'))) then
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
          -- a day closed after its class began closes the next one; only the act that calls this date off takes a begun class
          if s.state = 'scheduled' and s.starts_at <= v_now
             and (x.kind is distinct from 'cancelled' or p_by_hand is distinct from v_day) then
            v_begun := v_begun || jsonb_build_object('session_id', s.id, 'date', (s.starts_at at time zone v_zone)::date,
                                                     'starts_at', s.starts_at, 'reason', 'has_begun');
          elsif s.id is not null and s.state = 'scheduled' then
            if v_booked and p_booked = 'keep' then
              v_affected := v_affected || s.id;
            elsif v_booked and p_booked = 'move' then
              raise exception 'a class taken off the timetable cannot move with the people who booked it'
                    using errcode = 'DKO06', detail = 'booked_move_removed', hint = v_day::text;
            else
              -- #3636 cancel: the people booked are let go, paid back and told; the session goes as it would unbooked
              if v_booked then
                perform public.session_booked_call_off(s);
                v_called_off := v_called_off || s.id;
              end if;
              update public.sessions set state = 'cancelled',
                     state_reason = case when v_closed then 'closed' else 'exception' end
               where id = s.id;
              v_cancelled := v_cancelled + 1;
            end if;
          end if;
        else
          v_practitioner := coalesce(x.practitioner_id, e.practitioner_id);
          v_leaders := public.session_leaders_led_by(coalesce(x.leaders, v_entry_leaders), v_practitioner);
          v_capacity := coalesce(x.capacity, e.capacity);
          v_room := coalesce(x.room_id, e.room_id);
          select * into w from public.session_wall_instant(v_on, v_at, v_zone, e.dst_policy);
          -- the course follows the entry as the service does
          v_series := e.course_series_id;
          begin
            if s.id is null and w.instant <= v_now then
              if v_first then
                v_begun := v_begun || jsonb_build_object('session_id', null, 'date', v_on, 'starts_at', w.instant, 'reason', 'hour_over');
              end if;
            elsif s.id is null then
              insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at,
                                           ends_at, buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin,
                                           state, entry_id, recurrence_date, occurrence_index, entry_revision, wall_note)
              values (e.workspace_id, e.service_id, v_practitioner, v_room, e.course_series_id, w.instant,
                      w.instant + make_interval(mins => e.duration_minutes), e.buffer_before_minutes, e.buffer_after_minutes,
                      tstzrange(w.instant, w.instant, '[)'), v_capacity, 'timetable', 'scheduled', e.id, v_day, 0, e.revision,
                      w.note)
              on conflict (entry_id, recurrence_date, occurrence_index) where entry_id is not null do nothing
              returning * into s;
              if s.id is not null and jsonb_array_length(v_leaders) > 1 then
                perform public.session_leaders_write(s.id, v_leaders);
              end if;
              v_made := v_made + 1;
            elsif s.starts_at <= v_now or w.instant <= v_now then
              -- a class that has begun was given as it stands, and one to come does not go to an hour that is over: it is
              -- named when the timetable says something else by now
              if s.state = 'scheduled'
                 and ((s.starts_at, s.ends_at, s.practitioner_id, s.room_id, s.service_id, s.capacity, s.buffer_before_minutes,
                       s.buffer_after_minutes)
                      is distinct from (w.instant, w.instant + make_interval(mins => e.duration_minutes), v_practitioner, v_room,
                                        e.service_id, v_capacity, e.buffer_before_minutes, e.buffer_after_minutes)
                      or public.session_leaders_list(s.id) is distinct from v_leaders) then
                v_begun := v_begun || jsonb_build_object('session_id', s.id, 'date', (s.starts_at at time zone v_zone)::date,
                  'starts_at', s.starts_at, 'reason', case when s.starts_at <= v_now then 'has_begun' else 'hour_over' end);
              end if;
            elsif s.state = 'scheduled' or (s.state = 'cancelled' and s.state_reason in ('closed', 'exception', 'entry_changed'))
            then
              if s.starts_at is distinct from w.instant
                 or s.ends_at is distinct from w.instant + make_interval(mins => e.duration_minutes)
                 or s.practitioner_id is distinct from v_practitioner or s.room_id is distinct from v_room
                 or s.service_id is distinct from e.service_id or s.capacity is distinct from v_capacity
                 or s.course_series_id is distinct from v_series
                 or s.buffer_before_minutes is distinct from e.buffer_before_minutes
                 or s.buffer_after_minutes is distinct from e.buffer_after_minutes or s.state <> 'scheduled' then
                -- a booking under way is waited for, then seen: whether somebody is booked decides what happens here
                perform 1 from public.sessions t where t.id = s.id for update;
                v_booked := exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled');
                if v_booked and p_booked = 'keep' then
                  v_affected := v_affected || s.id;
                else
                  -- #3636 cancel: the people booked are let go first; the session then follows the change without them
                  if v_booked and p_booked = 'cancel' then
                    perform public.session_booked_call_off(s);
                    v_called_off := v_called_off || s.id;
                  end if;
                  -- the session and its leaders move together: who leads it is judged when both are written
                  set constraints public.session_leaders_stand, public.session_leaders_stand_on_session deferred;
                  update public.sessions
                     set service_id = e.service_id, practitioner_id = v_practitioner, room_id = v_room,
                         starts_at = w.instant, ends_at = w.instant + make_interval(mins => e.duration_minutes),
                         buffer_before_minutes = e.buffer_before_minutes, buffer_after_minutes = e.buffer_after_minutes,
                         capacity = v_capacity, course_series_id = v_series,
                         left_course_booked = v_series is null and (left_course_booked or (course_series_id is not null and v_booked)),
                         state = 'scheduled', state_reason = null,
                         entry_revision = e.revision, wall_note = w.note, revision = revision + 1
                   where id = s.id
                  returning * into s;
                  perform public.session_leaders_write(s.id, v_leaders);
                  set constraints public.session_leaders_stand, public.session_leaders_stand_on_session immediate;
                  -- #3636 move: the people booked keep their place and are told of the session as it now stands
                  if v_booked and p_booked = 'move' then
                    perform public.session_booked_moved(s);
                    v_moved := v_moved || s.id;
                  end if;
                  v_changed := v_changed + 1;
                end if;
              elsif public.session_leaders_list(s.id) is distinct from v_leaders then
                perform public.session_leaders_write(s.id, v_leaders);
                update public.sessions set revision = revision + 1, entry_revision = e.revision where id = s.id;
                v_changed := v_changed + 1;
              end if;
            end if;
          exception when sqlstate 'DKO15' then
            -- #4690 a booking holds the room's place then: the occurrence is skipped and reported, never double-booked
            get stacked diagnostics v_detail = pg_exception_detail;
            v_skipped := v_skipped || jsonb_build_object('date', v_on, 'reason',
              case when v_detail = 'room_reserved' then 'room_reserved' else 'room_place_booked' end);
          when sqlstate 'DKO02' then
            get stacked diagnostics v_detail = pg_exception_detail;
            raise exception '% on %', case when v_detail = 'room_taken' then 'the room is already taken'
                    when v_detail in ('room_activity', 'practitioner_activity', 'room_engagement') then sqlerrm
                    else 'the practitioner is already taken' end,
                  v_on using errcode = 'DKO02', detail = v_detail, hint = v_on::text;
          end;
        end if;
      end if;
      v_day := v_day + 7;
    end loop;
  end if;

  -- the entry's later sessions it no longer makes (retired, shortened, moved to another weekday, a course already whole); one
  -- that has begun was given all the same
  v_begun := v_begun || (select coalesce(jsonb_agg(jsonb_build_object('session_id', t.id, 'date', (t.starts_at at time zone v_zone)::date,
                                                     'starts_at', t.starts_at, 'reason', 'has_begun') order by t.starts_at), '[]')
                           from public.sessions t
                          where t.entry_id = e.id and t.recurrence_date >= v_today and t.recurrence_date <= p_until
                            and t.state = 'scheduled' and t.starts_at <= v_now and not (t.recurrence_date = any (v_seen)));
  for s in
    select * from public.sessions t
     where t.entry_id = e.id and t.recurrence_date >= v_today and t.recurrence_date <= p_until
       and t.state = 'scheduled' and t.starts_at > v_now and not (t.recurrence_date = any (v_seen))
  loop
    if exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled') then
      if p_booked = 'keep' then
        v_affected := v_affected || s.id;
        continue;
      elsif p_booked = 'move' then
        raise exception 'a class taken off the timetable cannot move with the people who booked it'
              using errcode = 'DKO06', detail = 'booked_move_removed', hint = s.recurrence_date::text;
      end if;
      perform public.session_booked_call_off(s);
      v_called_off := v_called_off || s.id;
    end if;
    update public.sessions set state = 'cancelled', state_reason = 'entry_changed' where id = s.id;
    v_cancelled := v_cancelled + 1;
  end loop;

  -- a course is booked whole: a session in it that nobody booked loses the price it had as a class. Each is locked first, as
  -- a booking locks it, and asked for its bookings again: a booking under way keeps the price it was made at
  if e.course_series_id is not null then
    for s in
      select * from public.sessions t
       where t.entry_id = e.id and t.course_series_id is not null and t.state = 'scheduled' and t.starts_at > public.business_now(e.workspace_id)
         and t.offered_price_minor is not null
       order by t.id for update
    loop
      update public.sessions t set offered_price_minor = null, currency = null
       where t.id = s.id
         and not exists (select 1 from public.session_bookings b where b.session_id = t.id and b.state <> 'cancelled');
    end loop;
  end if;

  -- the sessions made, changed or freed above cost what the service costs now; a price alone is not told as a change
  perform public.session_prices_follow(e.workspace_id, e.service_id, e.id);

  return jsonb_build_object('made', v_made, 'changed', v_changed, 'cancelled', v_cancelled,
                            'affected', to_jsonb(v_affected), 'skipped', v_skipped,
                            'moved', to_jsonb(v_moved), 'called_off', to_jsonb(v_called_off), 'begun', v_begun);
end;
$function$;
revoke execute on function public.session_generate(uuid, date, text, date) from public, anon, authenticated;
comment on function public.session_generate(uuid, date, text, date) is 'Writes the sessions of a timetable entry up to a day, as the entry and its exceptions stand; one that has begun stays as it is, unless its date is being called off by hand';

-- ── one date of its own ───────────────────────────────────────────────────────────────────────────────────────────────
-- Changes, moves, calls off or puts back one date of an entry: asked first whether that date can still change.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_exception_save(uuid, uuid, integer, date, jsonb, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$    raise exception 'the business is closed that day' using errcode = 'DKO01', detail = 'closed_day';
  end if;
$o$, $n$    raise exception 'the business is closed that day' using errcode = 'DKO01', detail = 'closed_day';
  end if;
  -- what has begun was given as it stands, and nothing is moved, or put back, to an hour that is over
  if v_kind is distinct from 'cancelled' then
    if exists (select 1 from public.sessions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date
                  and t.occurrence_index = 0 and t.starts_at <= public.business_now(p_workspace_id)) then
      raise exception 'the class has begun' using errcode = 'DKO01', detail = 'class_begun';
    end if;
    if (select i.instant from public.workspaces w cross join lateral public.session_wall_instant(
                coalesce((p_change ->> 'moved_to_date')::date, p_recurrence_date),
                coalesce((p_change ->> 'moved_to_time')::time, e.starts_local), w.timezone, e.dst_policy) i
         where w.id = p_workspace_id) <= public.business_now(p_workspace_id) then
      raise exception 'that hour is over' using errcode = 'DKO01', detail = 'hour_over';
    end if;
  end if;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$public.session_horizon(p_workspace_id), coalesce(p_booked, 'keep'));$o$,
    $n$public.session_horizon(p_workspace_id), coalesce(p_booked, 'keep'),
                                     case when v_kind = 'cancelled' then p_recurrence_date end);$n$);
  if v_def is null then
    raise exception 'an anchor of session_exception_save is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

-- ── a draft published ─────────────────────────────────────────────────────────────────────────────────────────────────
-- Applies the changes of a draft, all or none, and says what became of the booked classes and which classes stay.
-- restates 1167: 12 of 128 lines change
CREATE OR REPLACE FUNCTION public.session_change_set_publish(p_workspace_id uuid, p_set_id uuid, p_expected_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.session_change_sets;
  v_item jsonb;
  v_position bigint;
  v_entry uuid;
  v_expected int;
  v_revisions jsonb := '{}'::jsonb;
  v_result jsonb;
  v_applied jsonb := '[]'::jsonb;
  v_kept uuid[] := array[]::uuid[];
  v_moved uuid[] := array[]::uuid[];
  v_called_off uuid[] := array[]::uuid[];
  v_skipped jsonb := '{}'::jsonb;
  v_begun jsonb := '[]'::jsonb;
  v_outcome jsonb;
  v_state text;
  v_message text;
  v_detail text;
  v_hint text;
begin
  perform public.session_timetable_guard(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request_id", "reason": "missing"}'::jsonb, 'a request id is required');
  end if;
  select * into s from public.session_change_sets c
   where c.id = p_set_id and c.workspace_id = p_workspace_id for update;
  if s.id is null then
    raise exception 'no such draft' using errcode = 'DKO01', detail = 'set_unknown';
  end if;
  if s.state = 'published' then
    if s.published_request_id = p_request_id then
      return s.publish_outcome || '{"replayed": true}'::jsonb;
    end if;
    raise exception 'the draft is published' using errcode = 'DKO01', detail = 'set_published';
  end if;
  if s.revision is distinct from p_expected_revision then
    raise exception 'the draft changed since it was read' using errcode = 'DKO05', detail = s.revision::text;
  end if;
  perform public.session_timetable_lock(p_workspace_id);
  perform public.session_entries_lock(
    array(select (i ->> 'entry_id')::uuid from jsonb_array_elements(s.items) i where i ->> 'entry_id' ~* '^[0-9a-f-]{36}$'),
    array(select z.id::uuid
            from jsonb_array_elements(s.items) i
            cross join lateral (values (i -> 'entry'), (i -> 'change')) c(change)
            cross join lateral (
              select c.change ->> 'practitioner_id' as id
              union all
              select y ->> 'practitioner_id'
                from jsonb_array_elements(case when jsonb_typeof(c.change -> 'leaders') = 'array' then c.change -> 'leaders' else '[]' end) y) z
           where z.id ~* '^[0-9a-f-]{36}$'));

  for v_item, v_position in select i.value, i.ordinality from jsonb_array_elements(s.items) with ordinality i loop
    perform public.session_change_item_check(v_item, v_position::int);
    v_entry := (v_item ->> 'entry_id')::uuid;
    -- a second change to one entry is planned on the revision the first leaves
    v_expected := coalesce((v_revisions ->> v_entry::text)::int, (v_item ->> 'expected_revision')::int);
    begin
      if v_item ->> 'kind' = 'entry' then
        if (v_item ->> 'from') is not null then
          perform public.session_entry_hold(p_workspace_id, v_entry, v_expected, (v_item ->> 'from')::date,
                                            v_item -> 'entry');
        end if;
        v_result := public.session_entry_save(p_workspace_id, v_entry, v_expected, v_item -> 'entry',
                                              coalesce(v_item ->> 'booked', 'keep'));
      else
        v_result := public.session_exception_save(p_workspace_id, v_entry, v_expected,
                                                  (v_item ->> 'recurrence_date')::date, v_item -> 'change',
                                                  coalesce(v_item ->> 'booked', 'keep'));
      end if;
    -- the refusals of the timetable's commands, and a change whose values its table refuses
    exception when sqlstate 'DKO01' or sqlstate 'DKO02' or sqlstate 'DKO05' or sqlstate 'DKO06' or check_violation
                   or not_null_violation or foreign_key_violation or invalid_text_representation
                   or invalid_datetime_format or datetime_field_overflow then
      get stacked diagnostics v_state = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail,
                              v_hint = pg_exception_hint;
      -- the change's own code and detail; its position first in the hint, then the change's own hint (a day taken)
      raise exception 'change %: %', v_position, v_message using errcode = v_state, detail = v_detail,
            hint = 'item:' || v_position || coalesce(' ' || nullif(v_hint, ''), '');
    end;
    v_revisions := v_revisions || jsonb_build_object(v_result ->> 'entry_id', (v_result ->> 'revision')::int);
    -- the booked sessions the change left as they were, moved with their people, or called off for them
    v_kept := v_kept || array(select jsonb_array_elements_text(coalesce(v_result -> 'sessions' -> 'affected', '[]'))::uuid);
    v_moved := v_moved || array(select jsonb_array_elements_text(coalesce(v_result -> 'sessions' -> 'moved', '[]'))::uuid);
    v_called_off := v_called_off
      || array(select jsonb_array_elements_text(coalesce(v_result -> 'sessions' -> 'called_off', '[]'))::uuid);
    -- the classes that stay because they have begun, or because the hour they would be given at is over
    v_begun := v_begun || (select coalesce(jsonb_agg(b.value || jsonb_build_object('service_id', coalesce(k.service_id, t.service_id))), '[]')
                             from jsonb_array_elements(coalesce(v_result -> 'sessions' -> 'begun', '[]')) b
                             join public.session_timetable_entries t on t.id = (v_result ->> 'entry_id')::uuid
                             left join public.sessions k on k.id = (b.value ->> 'session_id')::uuid);
    -- each run makes all dates of the entry, so the last one says which it could not
    v_skipped := v_skipped || jsonb_build_object(v_result ->> 'entry_id', coalesce(v_result -> 'sessions' -> 'skipped', '[]'));
    v_applied := v_applied || jsonb_build_array(jsonb_build_object(
      'position', v_position, 'entry_id', v_result ->> 'entry_id', 'revision', (v_result ->> 'revision')::int));
  end loop;

  v_outcome := jsonb_build_object('set_id', s.id, 'revision', s.revision + 1, 'applied', v_applied,
    -- a session a later change called off or moved is named there, not as kept
    'kept', public.session_publish_list(array(select unnest(v_kept) except select unnest(v_moved || v_called_off))),
    'moved', public.session_publish_list(array(select unnest(v_moved) except select unnest(v_called_off))),
    'called_off', public.session_publish_list(v_called_off),
    'not_given', (select coalesce(jsonb_agg(jsonb_build_object('service_id', t.service_id, 'day', d.value ->> 'date',
                                                               'reason', d.value ->> 'reason')
                                            order by d.value ->> 'date', t.id), '[]')
                    from jsonb_each(v_skipped) k
                    join public.session_timetable_entries t on t.id = k.key::uuid
                    cross join lateral jsonb_array_elements(k.value) d),
    -- each once, however many changes left it as it was; one that a later change moved or called off does not stay
    'begun', (select coalesce(jsonb_agg(d.value order by d.value ->> 'starts_at', d.value ->> 'session_id'), '[]')
                from (select distinct b.value from jsonb_array_elements(v_begun) b) d
               where (d.value ->> 'session_id')::uuid is null
                  or (d.value ->> 'session_id')::uuid <> all (v_moved || v_called_off) and exists (select 1 from public.sessions k where k.id = (d.value ->> 'session_id')::uuid and k.state = 'scheduled'
                                and k.starts_at = (d.value ->> 'starts_at')::timestamptz)),
    -- whether the people moved or called off were told: not while the session notices are off
    'notified', public.feature_effective(p_workspace_id, 'sessionNotices'));
  update public.session_change_sets
     set state = 'published', published_at = public.business_now(p_workspace_id), published_request_id = p_request_id, publish_outcome = v_outcome,
         revision = revision + 1
   where id = s.id;
  return v_outcome;
end;
$function$;
revoke execute on function public.session_change_set_publish(uuid, uuid, int, uuid) from public, anon;
grant execute on function public.session_change_set_publish(uuid, uuid, int, uuid) to authenticated;

select public.set_deskilo_schema_version(1570);
