-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one internal function; a change of a draft may carry one more key, the answer of the publication has one more)
--
-- A weekly class that changes from a date on, and the dates a publication could not make so.
--
--   * A change of an entry in a draft may say `from`, the first date it is for. The dates before it keep the day, the time,
--     the leaders, the places and the room they have. The entry stays the entry: who booked a later date moves along, or is
--     let go and paid back, as the change says, and nobody loses their class because it became another one.
--   * session_generate skips a date whose room a booking holds (#4690) and names it. The publication now passes this on as
--     `not_given`: until now a class of the draft could miss a date and nobody was told.
-- Refusals: DKO01 item_malformed (`from` without its entry), not_a_recurrence (the entry has no session that day),
-- from_changes_more (what a single date cannot keep changes too: the weekday, the class or its course, its length and the time
-- around it, its places, or a room for a class that is online); the entry's own refusals as before.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── the dates before a change stay ─────────────────────────────────────────────────────────────────────────────────────
-- Writes down, as a change of its own, what every date from today to the day before [p_from] has now, so that an entry
-- changed as [p_entry] says leaves those dates alone. A date called off stays called off. [p_from] follows its entry again;
-- only the places it has of its own stay, since they may be taken.
create function public.session_entry_hold(
  p_workspace_id uuid, p_entry_id uuid, p_expected_revision int, p_from date, p_entry jsonb)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  e public.session_timetable_entries;
  v_zone text;
  v_today date := public.workspace_today(p_workspace_id);
  v_first date;
begin
  perform public.session_timetable_lock(p_workspace_id);
  perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
  select * into e from public.session_timetable_entries t where t.id = p_entry_id and t.workspace_id = p_workspace_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  if e.revision is distinct from p_expected_revision then
    raise exception 'the entry changed since it was read' using errcode = 'DKO05', detail = e.revision::text;
  end if;
  -- a year ahead at most: every date before it becomes a row
  if extract(isodow from p_from)::int <> e.weekday or p_from < e.valid_from or p_from > coalesce(e.valid_until, p_from)
     or p_from > v_today + 366 then
    raise exception 'the entry has no session that day' using errcode = 'DKO01', detail = 'not_a_recurrence';
  end if;
  if (p_entry ->> 'weekday')::int is distinct from e.weekday
     or (p_entry ->> 'service_id')::uuid is distinct from e.service_id
     or (p_entry ->> 'course_series_id')::uuid is distinct from e.course_series_id
     or coalesce(jsonb_typeof(p_entry -> 'course'), 'null') <> 'null'
     or (p_entry ->> 'duration_minutes')::int is distinct from e.duration_minutes
     or coalesce((p_entry ->> 'buffer_before_minutes')::int, 0) <> e.buffer_before_minutes
     or coalesce((p_entry ->> 'buffer_after_minutes')::int, 0) <> e.buffer_after_minutes
     or (p_entry ->> 'capacity')::int is distinct from e.capacity
     or (p_entry ->> 'valid_from')::date is distinct from e.valid_from
     or (p_entry ->> 'valid_until')::date < p_from
     or coalesce((p_entry ->> 'retired')::boolean, false)
     or (e.room_id is null and (p_entry ->> 'room_id') is not null) then
    raise exception 'from a date on a class changes its time, its room or who gives it' using errcode = 'DKO01',
          detail = 'from_changes_more';
  end if;

  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  v_first := greatest(e.valid_from, v_today);
  v_first := v_first + ((e.weekday - extract(isodow from v_first)::int + 7) % 7);
  insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind, moved_to_date,
                                                   moved_to_time, practitioner_id, room_id, leaders)
  select e.workspace_id, e.id, h.day, 'moved', h.on_day, h.at, h.lead, h.room,
         public.session_leaders_led_by(h.leaders, h.lead)
    from (select d.day,
                 coalesce((s.starts_at at time zone v_zone)::date, x.moved_to_date, d.day) as on_day,
                 coalesce((s.starts_at at time zone v_zone)::time, x.moved_to_time, e.starts_local) as at,
                 coalesce(s.practitioner_id, x.practitioner_id, e.practitioner_id) as lead,
                 coalesce(s.room_id, x.room_id, e.room_id) as room,
                 coalesce(public.session_leaders_list(s.id), x.leaders, public.session_entry_leaders_list(e.id)) as leaders
            from (select i::date as day from generate_series(v_first, p_from - 1, interval '7 days') i) d
            left join public.sessions s
              on s.entry_id = e.id and s.recurrence_date = d.day and s.occurrence_index = 0 and s.state = 'scheduled'
            left join public.session_timetable_exceptions x on x.entry_id = e.id and x.recurrence_date = d.day
           where x.kind is distinct from 'cancelled') h
  on conflict (workspace_id, entry_id, recurrence_date) do update
    set kind = excluded.kind, moved_to_date = excluded.moved_to_date, moved_to_time = excluded.moved_to_time,
        practitioner_id = excluded.practitioner_id, room_id = excluded.room_id, leaders = excluded.leaders;

  delete from public.session_timetable_exceptions t
   where t.entry_id = e.id and t.recurrence_date = p_from and t.capacity is null;
  update public.session_timetable_exceptions t
     set kind = 'places', moved_to_date = null, moved_to_time = null, practitioner_id = null, room_id = null, leaders = null
   where t.entry_id = e.id and t.recurrence_date = p_from;
end;
$fn$;
revoke execute on function public.session_entry_hold(uuid, uuid, int, date, jsonb) from public, anon, authenticated;
comment on function public.session_entry_hold(uuid, uuid, int, date, jsonb) is
  'Writes down what the dates of a timetable entry before a day have now, so that a change of the entry from that day on leaves them. Internal: it checks no permission, its callers do.';

-- ── the draft may say from when, the publication does it ───────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_change_item_check(jsonb, integer)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$     or (p_item ->> 'kind' = 'exception' and ($o$, $n$     or ((p_item ->> 'from') is not null and (p_item ->> 'kind' <> 'entry' or (p_item ->> 'entry_id') is null))
     or (p_item ->> 'kind' = 'exception' and ($n$);
  if v_def is null then
    raise exception 'an anchor of session_change_item_check is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The answer also names the dates a booking of the room keeps from being as the draft has them: not given, or as they were.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_change_set_publish(uuid, uuid, integer, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_called_off uuid[] := array[]::uuid[];
$o$, $n$  v_called_off uuid[] := array[]::uuid[];
  v_skipped jsonb := '{}'::jsonb;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$      if v_item ->> 'kind' = 'entry' then
$o$, $n$      if v_item ->> 'kind' = 'entry' then
        if (v_item ->> 'from') is not null then
          perform public.session_entry_hold(p_workspace_id, v_entry, v_expected, (v_item ->> 'from')::date,
                                            v_item -> 'entry');
        end if;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    v_applied := v_applied || $o$, $n$    -- each run makes all dates of the entry, so the last one says which it could not
    v_skipped := v_skipped || jsonb_build_object(v_result ->> 'entry_id', coalesce(v_result -> 'sessions' -> 'skipped', '[]'));
    v_applied := v_applied || $n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    'called_off', public.session_publish_list(v_called_off),
$o$, $n$    'called_off', public.session_publish_list(v_called_off),
    'not_given', (select coalesce(jsonb_agg(jsonb_build_object('service_id', t.service_id, 'day', d.value ->> 'date',
                                                               'reason', d.value ->> 'reason')
                                            order by d.value ->> 'date', t.id), '[]')
                    from jsonb_each(v_skipped) k
                    join public.session_timetable_entries t on t.id = k.key::uuid
                    cross join lateral jsonb_array_elements(k.value) d),
$n$);
  if v_def is null then
    raise exception 'an anchor of session_change_set_publish is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1354);
