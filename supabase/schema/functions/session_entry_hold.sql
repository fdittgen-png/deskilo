-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entry_hold(p_workspace_id uuid, p_entry_id uuid, p_expected_revision integer, p_from date, p_entry jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
