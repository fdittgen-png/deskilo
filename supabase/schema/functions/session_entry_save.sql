-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entry_save(p_workspace_id uuid, p_entry_id uuid, p_expected_revision integer, p_entry jsonb, p_booked text DEFAULT 'keep'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.session_timetable_entries;
  v_service public.services;
  v_result jsonb;
  v_series uuid := (p_entry ->> 'course_series_id')::uuid;
  v_course jsonb := nullif(p_entry -> 'course', 'null'::jsonb);
  v_leaders jsonb := nullif(p_entry -> 'leaders', 'null'::jsonb);
  v_lead uuid;
begin
  perform public.session_timetable_guard(p_workspace_id);
  perform public.session_timetable_lock(p_workspace_id);
  -- #3636 what becomes of the booked sessions the change touches: keep, move with it, or cancel (the people booked
  -- are told while the session notices are on)
  if coalesce(p_booked, 'keep') not in ('keep', 'move', 'cancel') then
    raise exception 'a booked session is kept, moved or cancelled' using errcode = 'DKO01', detail = 'booked_unknown';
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
  if v_leaders is not null then
    v_leaders := public.session_leaders_given(p_workspace_id, v_service.id, v_leaders, p_entry ->> 'practitioner_id');
  end if;
  v_lead := coalesce(v_leaders -> 0 ->> 'practitioner_id', p_entry ->> 'practitioner_id')::uuid;
  -- the title, the number of sessions and the price sent with an entry are those of the course it already gives
  if v_series is null and v_course is not null then
    select cs.id into v_series from public.session_course_series cs
     where cs.workspace_id = p_workspace_id and cs.id = e.course_series_id and cs.service_id = v_service.id;
  end if;
  if v_series is null and v_course is null and v_service.offered_as = 'course' then
    raise exception 'a course is timetabled as its series' using errcode = 'DKO01', detail = 'course_series_required';
  end if;
  if v_series is null and v_course is not null and v_service.offered_as <> 'course' then
    raise exception 'this service is not offered as a course' using errcode = 'DKO01', detail = 'course_not_offered';
  end if;
  if v_series is not null or v_course is not null then
    v_series := public.session_course_series_save(p_workspace_id, v_service.id, v_series, v_course);
  end if;
  -- a copy names the session it copies; one session is copied into one date once
  if p_entry_id is null and (p_entry ->> 'copied_from_entry_id') is not null then
    perform pg_advisory_xact_lock(hashtextextended('session_copy:' || (p_entry ->> 'copied_from_entry_id'), 0));
    if exists (select 1 from public.session_timetable_entries t
                where t.workspace_id = p_workspace_id and t.retired_at is null
                  and t.copied_from_entry_id = (p_entry ->> 'copied_from_entry_id')::uuid
                  and t.copied_from_date = (p_entry ->> 'copied_from_date')::date
                  and t.valid_from = (p_entry ->> 'valid_from')::date) then
      raise exception 'this session was already copied into that date' using errcode = 'DKO01', detail = 'already_copied',
            hint = p_entry ->> 'valid_from';
    end if;
  end if;

  if p_entry_id is null then
    insert into public.session_timetable_entries (workspace_id, service_id, practitioner_id, room_id, course_series_id, weekday,
      starts_local, duration_minutes, buffer_before_minutes, buffer_after_minutes, capacity, valid_from, valid_until, dst_policy,
      copied_from_entry_id, copied_from_date)
    values (p_workspace_id, v_service.id, v_lead, (p_entry ->> 'room_id')::uuid,
      v_series, (p_entry ->> 'weekday')::int, (p_entry ->> 'starts_local')::time,
      coalesce((p_entry ->> 'duration_minutes')::int, v_service.duration_minutes),
      coalesce((p_entry ->> 'buffer_before_minutes')::int, 0), coalesce((p_entry ->> 'buffer_after_minutes')::int, 0),
      coalesce((p_entry ->> 'capacity')::int, v_service.usual_capacity), (p_entry ->> 'valid_from')::date,
      (p_entry ->> 'valid_until')::date, coalesce(p_entry ->> 'dst_policy', 'earlier'),
      (p_entry ->> 'copied_from_entry_id')::uuid, (p_entry ->> 'copied_from_date')::date)
    returning * into e;
  else
    update public.session_timetable_entries
       set service_id = v_service.id,
           practitioner_id = v_lead,
           room_id = (p_entry ->> 'room_id')::uuid,
           course_series_id = v_series,
           weekday = (p_entry ->> 'weekday')::int,
           starts_local = (p_entry ->> 'starts_local')::time,
           duration_minutes = coalesce((p_entry ->> 'duration_minutes')::int, v_service.duration_minutes),
           buffer_before_minutes = coalesce((p_entry ->> 'buffer_before_minutes')::int, 0),
           buffer_after_minutes = coalesce((p_entry ->> 'buffer_after_minutes')::int, 0),
           capacity = coalesce((p_entry ->> 'capacity')::int, v_service.usual_capacity),
           valid_from = (p_entry ->> 'valid_from')::date,
           valid_until = (p_entry ->> 'valid_until')::date,
           dst_policy = coalesce(p_entry ->> 'dst_policy', 'earlier'),
           retired_at = case when coalesce((p_entry ->> 'retired')::boolean, false) then coalesce(retired_at, public.business_now(p_workspace_id)) end,
           revision = revision + 1
     where id = p_entry_id
    returning * into e;
  end if;

  if v_leaders is not null then
    perform public.session_entry_leaders_write(e.id, v_leaders);
  end if;
  v_result := public.session_generate(e.id, public.session_horizon(p_workspace_id), coalesce(p_booked, 'keep'));
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'sessions', v_result);
end;
$function$
