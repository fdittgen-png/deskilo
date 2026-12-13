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
begin
  perform public.session_timetable_guard(p_workspace_id);
  -- #3636 what becomes of the booked sessions the change touches: keep, move with it, or cancel; the people booked
  -- are told of a move or a cancel, so neither is done while the session notices are off
  if coalesce(p_booked, 'keep') not in ('keep', 'move', 'cancel') then
    raise exception 'a booked session is kept, moved or cancelled' using errcode = 'DKO01', detail = 'booked_unknown';
  end if;
  if coalesce(p_booked, 'keep') <> 'keep' and not public.feature_effective(p_workspace_id, 'sessionNotices') then
    raise exception 'moving or cancelling booked sessions comes with their notices' using errcode = 'DKO06',
          detail = 'notices_off';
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

  v_result := public.session_generate(e.id, public.session_horizon(p_workspace_id), coalesce(p_booked, 'keep'));
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'sessions', v_result);
end;
$function$
