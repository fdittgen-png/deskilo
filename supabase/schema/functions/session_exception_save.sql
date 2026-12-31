-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_exception_save(p_workspace_id uuid, p_entry_id uuid, p_expected_revision integer, p_recurrence_date date, p_change jsonb, p_booked text DEFAULT 'keep'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.session_timetable_entries;
  v_kind text := p_change ->> 'kind';
  v_result jsonb;
  x public.session_timetable_exceptions;
  s public.sessions;
  v_lead uuid := (p_change ->> 'practitioner_id')::uuid;
  v_leaders jsonb;
  v_capacity int;
  v_booked int;
begin
  perform public.session_timetable_guard(p_workspace_id);
  perform public.session_timetable_lock(p_workspace_id);
  -- #3636 what becomes of the booked sessions the change touches: keep, move with it, or cancel (the people booked
  -- are told while the session notices are on)
  if coalesce(p_booked, 'keep') not in ('keep', 'move', 'cancel') then
    raise exception 'a booked session is kept, moved or cancelled' using errcode = 'DKO01', detail = 'booked_unknown';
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

  select * into x from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
  if p_change is not null and v_kind is distinct from 'cancelled' then
    v_capacity := case when p_change ? 'capacity' then (p_change ->> 'capacity')::int else x.capacity end;
    if p_change ? 'leaders' then
      v_leaders := nullif(p_change -> 'leaders', 'null'::jsonb);
      if v_leaders is not null then
        v_leaders := public.session_leaders_given(p_workspace_id, e.service_id, v_leaders, p_change ->> 'practitioner_id');
      end if;
    elsif x.leaders is not null then
      v_leaders := public.session_leaders_led_by(x.leaders, coalesce(v_lead, x.practitioner_id));
    end if;
    v_lead := coalesce((v_leaders -> 0 ->> 'practitioner_id')::uuid, v_lead);
  end if;

  if p_change is null then
    delete from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
  else
    insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind, moved_to_date,
                                                     moved_to_time, practitioner_id, room_id, leaders, capacity)
    values (p_workspace_id, e.id, p_recurrence_date, v_kind, (p_change ->> 'moved_to_date')::date,
            (p_change ->> 'moved_to_time')::time, v_lead, (p_change ->> 'room_id')::uuid,
            v_leaders, v_capacity)
    on conflict (workspace_id, entry_id, recurrence_date) do update
      set kind = excluded.kind, moved_to_date = excluded.moved_to_date, moved_to_time = excluded.moved_to_time,
          practitioner_id = excluded.practitioner_id, room_id = excluded.room_id,
          leaders = excluded.leaders, capacity = excluded.capacity;
  end if;
  -- nobody is put onto a time they are away; calling the date off is always possible
  if v_kind is distinct from 'cancelled' then
    perform public.session_date_present(e, x, p_recurrence_date);
    -- The way from or to a place elsewhere may be too short: the planner decides, and says why. The reason stays in the change
    -- as it was laid down. A date that goes back to its weekly place is asked nothing.
    if p_change is not null and coalesce(btrim(p_change ->> 'travel_reason'), '') = ''
       and public.session_date_travel_short(e, x, p_recurrence_date) then
      raise exception 'the time to get there is short' using errcode = 'DKO02', detail = 'travel_short',
            hint = coalesce((p_change ->> 'moved_to_date')::date, p_recurrence_date)::text;
    end if;
  end if;
  -- The places of the date, never fewer than are taken. They change on a booked date too: everybody booked keeps their
  -- place, so there is nothing to keep, move or call off.
  if v_capacity is distinct from x.capacity and v_kind is distinct from 'cancelled' then
    perform public.session_entries_lock(array[e.id]);
    select * into s from public.sessions t
     where t.entry_id = e.id and t.recurrence_date = p_recurrence_date and t.occurrence_index = 0 and t.state = 'scheduled' for update;
    v_booked := public.session_places_taken(s.id);
    if coalesce(v_capacity, e.capacity) < v_booked then
      perform public.refuse('DKO01', jsonb_build_object('reason', 'places_booked', 'booked', v_booked), 'more places are booked that day');
    end if;
    update public.sessions set capacity = coalesce(v_capacity, e.capacity), revision = revision + 1
     where id = s.id and capacity <> coalesce(v_capacity, e.capacity);
  end if;
  update public.session_timetable_entries set revision = revision + 1 where id = e.id returning * into e;

  v_result := public.session_generate(e.id, public.session_horizon(p_workspace_id), coalesce(p_booked, 'keep'),
                                     case when v_kind = 'cancelled' then p_recurrence_date end);
  -- more places than before go to the people waiting first
  if coalesce(v_capacity, e.capacity) > s.capacity then
    while public.session_promote_first(p_workspace_id, s.id) is not null loop
    end loop;
  end if;
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'sessions', v_result);
end;
$function$
