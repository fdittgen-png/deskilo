-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one notice kind and its event type; session_generate gains a defaulted p_booked; session_entry_save and
--  session_exception_save patched at two anchors each; the draft's item check, the publication, the notice judge and
--  the dispatcher restated; event_type_view_permissions and event_type_waits_for_decision patched at one anchor each)
--
-- #3636 (studio S7, the booked classes' question): a change in the planner's draft that touches a class somebody booked
-- carries its answer -- keep, move with the change, or cancel -- as `booked` on that change, and the publication sends it
-- as p_booked to session_entry_save / session_exception_save, all or none (the change set of 1092).
--   * keep: as before (1074, 1131): the booked session stays as it was and the publication names it as kept.
--   * move: the booked session follows the change (its day, time, room or practitioner); every person holding a place
--     in it keeps it and is told once, through #3639's outbox: a `session_moved` notice per booking, its occasion the
--     session's new revision (moved again, the later notice speaks and the earlier one is dropped as superseded).
--     A change that takes the class off the timetable cannot move it: refused (DKO06 booked_move_removed).
--   * cancel: every booking of the session is cancelled, what paid for it comes back once (the pass credit,
--     session_entitlement_give_back, which gives a use back only while it is used), and each person is told once
--     (`session_called_off`, its occasion the session). The session itself follows the change: off the timetable, or at
--     its new time without them.
--   Move and cancel always work (decision of 13 Dec): with the session notices off they are applied all the same (the
--   places kept, or the bookings cancelled and paid back once) and no notice is queued; the publication's answer says
--   so (`notified` false), and the planner says the members are not notified. A replayed publication answers the first
--   one and writes nothing more; a refused one applies nothing, so nobody is told and nothing comes back.
-- Refusals: DKO01 booked_unknown an answer other than keep, move or cancel; DKO06 booked_move_removed.

-- ── 1. the notice kind and its event type ───────────────────────────────────────────────────────────────────────────
-- audience: the person told, and whoever manages the services (as session_notices since 1078)
alter table public.session_notices drop constraint if exists session_notices_kind_check;
alter table public.session_notices
  add constraint session_notices_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved')),
  alter column kind set not null;
alter table public.session_notice_deliveries drop constraint if exists session_notice_deliveries_kind_check;
alter table public.session_notice_deliveries
  add constraint session_notice_deliveries_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved'));

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('session_moved') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'session_moved'));
    end if;
  end loop;

  -- nobody reads a person's session notices but that person
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.event_type_view_permissions(text)'::regprocedure),
    $o$'session_place_offered', 'session_called_off') then array[]::text[]$o$,
    $n$'session_place_offered', 'session_called_off', 'session_moved') then array[]::text[]$n$);
  if v_def is null then
    raise exception 'event_type_view_permissions is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;

  -- nobody decides a notice
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.event_type_waits_for_decision(text)'::regprocedure),
    $o$'session_place_offered', 'session_called_off') then false$o$,
    $n$'session_place_offered', 'session_called_off', 'session_moved') then false$n$);
  if v_def is null then
    raise exception 'event_type_waits_for_decision is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$types$;

-- one account entry per notice, whatever its kind
drop index if exists public.events_session_notice_once;
create unique index events_session_notice_once on public.events ((payload ->> 'notice_id'))
  where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved');

-- ── 2. what is told to the people booked ────────────────────────────────────────────────────────────────────────────
-- [p_s] called off for the people holding a place in it: each booking cancelled, what paid for it given back (once: a
-- use comes back only while it is used), each person told once while the session notices are on. The caller holds the
-- session's entry lock.
create or replace function public.session_booked_call_off(p_s public.sessions)
returns int language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_b public.session_bookings;
  v_count int := 0;
  v_tell boolean := public.feature_effective(p_s.workspace_id, 'sessionNotices');
begin
  for v_b in select * from public.session_bookings b
              where b.workspace_id = p_s.workspace_id and b.session_id = p_s.id and b.state <> 'cancelled'
              order by b.id for update
  loop
    update public.session_bookings
       set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
           cancelled_at = now(), cancelled_late = false
     where id = v_b.id;
    perform public.session_entitlement_give_back(p_s.workspace_id, v_b.id);
    -- the booking as it was: the notice says whether what paid for it comes back; none with the notices off
    if v_tell then
      perform public.session_notice(v_b, 'session_called_off', p_s.id::text);
    end if;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$fn$;
revoke execute on function public.session_booked_call_off(public.sessions) from public, anon, authenticated;

-- [p_s] moved (as it now stands): each person holding a place in it keeps it and is told once for this revision, while
-- the session notices are on.
create or replace function public.session_booked_moved(p_s public.sessions)
returns int language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_b public.session_bookings;
  v_count int := 0;
begin
  if not public.feature_effective(p_s.workspace_id, 'sessionNotices') then
    return 0;
  end if;
  for v_b in select * from public.session_bookings b
              where b.workspace_id = p_s.workspace_id and b.session_id = p_s.id and b.state <> 'cancelled'
              order by b.id
  loop
    perform public.session_notice(v_b, 'session_moved', 'r' || p_s.revision);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$fn$;
revoke execute on function public.session_booked_moved(public.sessions) from public, anon, authenticated;

-- ── 3. the sessions an entry makes, with the booked ones' answer ────────────────────────────────────────────────────
drop function if exists public.session_generate(uuid, date);
-- restates 1074: 37 of 171 lines change
create or replace function public.session_generate(p_entry_id uuid, p_until date, p_booked text default 'keep')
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
  v_moved uuid[] := array[]::uuid[];
  v_called_off uuid[] := array[]::uuid[];
  v_detail text;
  v_start date;
  v_skipped jsonb := '[]'::jsonb;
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
          v_room := coalesce(x.room_id, e.room_id);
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
                if v_booked and p_booked = 'keep' then
                  v_affected := v_affected || s.id;
                else
                  -- #3636 cancel: the people booked are let go first; the session then follows the change without them
                  if v_booked and p_booked = 'cancel' then
                    perform public.session_booked_call_off(s);
                    v_called_off := v_called_off || s.id;
                  end if;
                  update public.sessions
                     set service_id = e.service_id, practitioner_id = v_practitioner, room_id = v_room,
                         starts_at = w.instant, ends_at = w.instant + make_interval(mins => e.duration_minutes),
                         buffer_before_minutes = e.buffer_before_minutes, buffer_after_minutes = e.buffer_after_minutes,
                         capacity = e.capacity, state = 'scheduled', state_reason = null, entry_revision = e.revision,
                         wall_note = w.note, revision = revision + 1
                   where id = s.id
                  returning * into s;
                  -- #3636 move: the people booked keep their place and are told of the session as it now stands
                  if v_booked and p_booked = 'move' then
                    perform public.session_booked_moved(s);
                    v_moved := v_moved || s.id;
                  end if;
                  v_changed := v_changed + 1;
                end if;
              end if;
            end if;
          exception when sqlstate 'DKO15' then
            -- #4690 a booking holds the room's place then: the occurrence is skipped and reported, never double-booked
            v_skipped := v_skipped || jsonb_build_object('date', v_on, 'reason', 'room_place_booked');
          when sqlstate 'DKO02' then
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

  return jsonb_build_object('made', v_made, 'changed', v_changed, 'cancelled', v_cancelled,
                            'affected', to_jsonb(v_affected), 'skipped', v_skipped,
                            'moved', to_jsonb(v_moved), 'called_off', to_jsonb(v_called_off));
end;
$fn$;
revoke execute on function public.session_generate(uuid, date, text) from public, anon, authenticated;

-- ── 4. the timetable's commands take the answer ─────────────────────────────────────────────────────────────────────
do $patch$
declare
  v_fn text;
  v text;
begin
  foreach v_fn in array array['public.session_entry_save(uuid,uuid,integer,jsonb,text)',
                              'public.session_exception_save(uuid,uuid,integer,date,jsonb,text)'] loop
    v := pg_temp.anchor_replace(pg_get_functiondef(v_fn::regprocedure),
      E'  if coalesce(p_booked, ''keep'') <> ''keep'' then\n    raise exception ''moving or cancelling booked sessions comes with their notices'' using errcode = ''DKO06'';\n  end if;',
      E'  -- #3636 what becomes of the booked sessions the change touches: keep, move with it, or cancel (the people booked\n'
      || E'  -- are told while the session notices are on)\n'
      || E'  if coalesce(p_booked, ''keep'') not in (''keep'', ''move'', ''cancel'') then\n'
      || E'    raise exception ''a booked session is kept, moved or cancelled'' using errcode = ''DKO01'', detail = ''booked_unknown'';\n'
      || E'  end if;');
    if v is null then
      raise exception '% refuses p_booked elsewhere than expected', v_fn using errcode = 'P0001';
    end if;
    v := pg_temp.anchor_replace(v,
      'public.session_generate(e.id, public.session_horizon(p_workspace_id));',
      'public.session_generate(e.id, public.session_horizon(p_workspace_id), coalesce(p_booked, ''keep''));');
    if v is null then
      raise exception '% makes its sessions elsewhere than expected', v_fn using errcode = 'P0001';
    end if;
    execute v;
  end loop;
end
$patch$;

-- ── 5. the draft carries the answer, the publication sends it ───────────────────────────────────────────────────────
-- restates 1092
-- A change of a draft is read before it is kept or applied: an entry (its whole shape, the revision read when it changes
-- one) or a date of an entry; either may say what becomes of the booked sessions it touches (keep, move, cancel).
create or replace function public.session_change_item_check(p_item jsonb, p_position int)
returns void language plpgsql immutable set search_path = public as $fn$
begin
  if jsonb_typeof(p_item) <> 'object'
     or coalesce(p_item ->> 'kind', '') not in ('entry', 'exception')
     or (p_item ->> 'kind' = 'entry' and (jsonb_typeof(p_item -> 'entry') is distinct from 'object'
         or ((p_item ->> 'entry_id') is not null and (p_item ->> 'expected_revision') is null)))
     or (p_item ->> 'kind' = 'exception' and ((p_item ->> 'entry_id') is null or (p_item ->> 'expected_revision') is null
         or (p_item ->> 'recurrence_date') is null
         or coalesce(jsonb_typeof(p_item -> 'change'), 'null') not in ('object', 'null')))
     or coalesce(p_item ->> 'booked', 'keep') not in ('keep', 'move', 'cancel') then
    raise exception 'change % of the draft cannot be read', p_position using errcode = 'DKO01',
          detail = 'item_malformed', hint = 'item:' || p_position;
  end if;
end;
$fn$;
revoke execute on function public.session_change_item_check(jsonb, int) from public, anon, authenticated;

-- The draft applied whole or not at all, once per request; each change sends what becomes of the booked sessions it
-- touches. The answer names the changes applied, the booked sessions kept as they were, those moved with their people
-- and those called off for them, each once, in the order they start; a replay answers the same.
-- restates 1131: 16 of 88 lines change
create or replace function public.session_change_set_publish(
  p_workspace_id uuid, p_set_id uuid, p_expected_revision int, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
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

  for v_item, v_position in select i.value, i.ordinality from jsonb_array_elements(s.items) with ordinality i loop
    perform public.session_change_item_check(v_item, v_position::int);
    v_entry := (v_item ->> 'entry_id')::uuid;
    -- a second change to one entry is planned on the revision the first leaves
    v_expected := coalesce((v_revisions ->> v_entry::text)::int, (v_item ->> 'expected_revision')::int);
    begin
      if v_item ->> 'kind' = 'entry' then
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
    v_applied := v_applied || jsonb_build_array(jsonb_build_object(
      'position', v_position, 'entry_id', v_result ->> 'entry_id', 'revision', (v_result ->> 'revision')::int));
  end loop;

  v_outcome := jsonb_build_object('set_id', s.id, 'revision', s.revision + 1, 'applied', v_applied,
    -- a session a later change called off or moved is named there, not as kept
    'kept', public.session_publish_list(array(select unnest(v_kept) except select unnest(v_moved || v_called_off))),
    'moved', public.session_publish_list(array(select unnest(v_moved) except select unnest(v_called_off))),
    'called_off', public.session_publish_list(v_called_off),
    -- whether the people moved or called off were told: not while the session notices are off
    'notified', public.feature_effective(p_workspace_id, 'sessionNotices'));
  update public.session_change_sets
     set state = 'published', published_at = now(), published_request_id = p_request_id, publish_outcome = v_outcome,
         revision = revision + 1
   where id = s.id;
  return v_outcome;
end;
$fn$;
revoke execute on function public.session_change_set_publish(uuid, uuid, int, uuid) from public, anon;

-- The sessions [p_ids] named in a publication's answer: each once, with its start and its service, as they start.
create or replace function public.session_publish_list(p_ids uuid[])
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('session_id', k.id, 'starts_at', k.starts_at, 'service_id', k.service_id)
                            order by k.starts_at, k.id), '[]')
    from public.sessions k where k.id = any(p_ids)
$fn$;
revoke execute on function public.session_publish_list(uuid[]) from public, anon, authenticated;

-- ── 6. the job judges and sends a move ──────────────────────────────────────────────────────────────────────────────
-- Why [p_n] must not be sent now, or null to send it: read just before the send, from the state as it is. A booking
-- called off for its person (the session off, or the session going on without them) is told; a move is told while the
-- session still stands as that revision.
-- restates 1166
create or replace function public.session_notice_drop_reason(p_n public.session_notices)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_m public.members;
  v_s public.sessions;
  v_b public.session_bookings;
begin
  if not public.feature_effective(p_n.workspace_id, 'sessionNotices') then
    return 'feature_off';
  end if;
  select * into v_m from public.members m where m.workspace_id = p_n.workspace_id and m.id = p_n.member_id;
  if v_m.id is null or v_m.status <> 'active' or v_m.user_id is null then
    return 'no_recipient';
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_n.workspace_id and s.id = p_n.session_id;
  select * into v_b from public.session_bookings b where b.workspace_id = p_n.workspace_id and b.id = p_n.booking_id;
  if p_n.kind = 'session_called_off' then
    if v_s.state <> 'cancelled' and v_b.state <> 'cancelled' then return 'superseded'; end if;
  elsif p_n.kind = 'session_moved' then
    if v_b.state = 'cancelled' or v_s.state <> 'scheduled' or p_n.occasion <> 'r' || v_s.revision then
      return 'superseded';
    end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  elsif p_n.kind = 'session_place_offered' then
    if v_b.state <> 'offered' or v_b.offered_until <= now() or v_s.state <> 'scheduled' then return 'superseded'; end if;
  elsif p_n.kind = 'session_booked' then
    if v_b.state <> 'booked' or v_s.state <> 'scheduled' then return 'superseded'; end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  elsif p_n.kind = 'session_reminder' then
    if v_b.state <> 'booked' or v_s.state <> 'scheduled' or p_n.occasion <> public.session_reminder_occasion(v_s) then
      return 'superseded';
    end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  end if;
  if p_n.kind in ('session_booked', 'session_reminder')
     and exists (select 1 from public.session_notice_choices c
                  where c.workspace_id = p_n.workspace_id and c.member_id = p_n.member_id and c.kind = p_n.kind
                    and not c.enabled) then
    return 'declined';
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_notice_drop_reason(public.session_notices) from public, anon, authenticated;

-- The minute's work: answers reconciled, retries judged again and sent, missing reminders queued, due notices judged
-- again and sent (an account entry and a push delivery each). At most [p_limit] of each per run.
-- restates 1166: 1 of 90 lines change
create or replace function public.session_notices_dispatch(p_limit int default 200)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_n public.session_notices;
  v_d public.session_notice_deliveries;
  v_b public.session_bookings;
  v_s public.sessions;
  v_reason text;
  v_event uuid;
  v_answered int;
  v_retried int := 0;
  v_reminders int := 0;
  v_sent int := 0;
  v_dropped int := 0;
begin
  v_answered := public.session_notice_reconcile();

  for v_d in select * from public.session_notice_deliveries d
              where d.state = 'retry' and d.next_attempt_at <= now()
              order by d.next_attempt_at limit p_limit for update skip locked
  loop
    select * into v_n from public.session_notices n where n.id = v_d.notice_id;
    if public.session_notice_drop_reason(v_n) is not null then
      update public.session_notice_deliveries set state = 'dropped', next_attempt_at = null where id = v_d.id;
    else
      perform public.session_notice_push(v_d.id);
      v_retried := v_retried + 1;
    end if;
  end loop;

  -- a reminder the queue lacks: a moved session's next one, or a booking older than the queue
  for v_b in
    select b.* from public.session_bookings b
      join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
     cross join lateral (select (public.setting_value(b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int as lead) l
     where b.state = 'booked' and s.state = 'scheduled'
       and s.starts_at > now()
       and l.lead > 0 and s.starts_at - make_interval(mins => l.lead) <= now()
       and b.created_datetime < s.starts_at - make_interval(mins => l.lead)
       and not exists (select 1 from public.session_notices n
                        where n.workspace_id = b.workspace_id and n.booking_id = b.id and n.kind = 'session_reminder'
                          and n.occasion = public.session_reminder_occasion(s))
       and public.feature_effective(b.workspace_id, 'sessionNotices')
     order by s.starts_at limit p_limit
  loop
    perform public.session_reminder_enqueue(v_b);
    v_reminders := v_reminders + 1;
  end loop;

  for v_n in select * from public.session_notices q
              where q.state = 'queued' and q.due_at <= now()
              order by q.due_at limit p_limit for update skip locked
  loop
    v_reason := public.session_notice_drop_reason(v_n);
    if v_reason is not null then
      update public.session_notices set state = 'dropped', dropped_reason = v_reason, decided_at = now() where id = v_n.id;
      v_dropped := v_dropped + 1;
      continue;
    end if;
    select * into v_s from public.sessions s where s.workspace_id = v_n.workspace_id and s.id = v_n.session_id;
    select * into v_b from public.session_bookings b where b.workspace_id = v_n.workspace_id and b.id = v_n.booking_id;
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_n.workspace_id, v_n.kind, 'created', v_n.member_id, v_n.member_id,
            jsonb_strip_nulls(jsonb_build_object(
              'notice_id', v_n.id, 'session_id', v_n.session_id, 'booking_id', v_n.booking_id,
              'service_id', v_s.service_id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'revision', v_n.revision,
              'offered_until', case when v_n.kind = 'session_place_offered' then v_b.offered_until end,
              'reason', case when v_n.kind = 'session_called_off' then v_s.state_reason end,
              'paid_back', case when v_n.kind = 'session_called_off' then v_n.facts ? 'paid_kind' end)),
            'applied')
    on conflict ((payload ->> 'notice_id'))
      where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved')
      do nothing
    returning id into v_event;
    insert into public.session_notice_deliveries (workspace_id, notice_id, member_id, kind, channel, revision, state, event_id)
    values (v_n.workspace_id, v_n.id, v_n.member_id, v_n.kind, 'feed', v_n.revision, 'delivered', v_event),
           (v_n.workspace_id, v_n.id, v_n.member_id, v_n.kind, 'push', v_n.revision, 'pending', v_event)
    on conflict (workspace_id, notice_id, member_id, kind, channel) do nothing;
    update public.session_notices set state = 'sent', event_id = v_event, delivered_at = now(), decided_at = now()
     where id = v_n.id;
    select * into v_d from public.session_notice_deliveries d
     where d.workspace_id = v_n.workspace_id and d.notice_id = v_n.id and d.channel = 'push';
    perform public.session_notice_push(v_d.id);
    v_sent := v_sent + 1;
  end loop;

  return jsonb_build_object('answered', v_answered, 'retried', v_retried, 'reminders_queued', v_reminders,
                            'sent', v_sent, 'dropped', v_dropped);
end;
$fn$;
revoke execute on function public.session_notices_dispatch(int) from public, anon, authenticated;

select public.set_deskilo_schema_version(1167);
