-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns on the timetable entries, empty; session_entry_save restated from 1074)
--
-- #3636 (studio S7) -- a week copied in the planner: each session of the week before that its own entry does not bring
-- back becomes an entry of one date in the new week, which names the session it was copied from (the entry and the date
-- of that session). A session copied once into a date is not copied into it again: the second copy is refused (DKO01
-- already_copied), so a copy sent twice makes nothing twice. The copy reaches nobody until its draft is published.
--
-- DKO01 already_copied: the session named was already copied into that date

-- audience: all row readers (whoever reads the timetable reads where a copied class came from)
alter table public.session_timetable_entries
  add column copied_from_entry_id uuid,
  add column copied_from_date date,
  add constraint session_timetable_entries_copied_from_check
    check ((copied_from_entry_id is null) = (copied_from_date is null)),
  add constraint session_timetable_entries_copied_from_fkey
    foreign key (workspace_id, copied_from_entry_id) references public.session_timetable_entries (workspace_id, id);

create unique index session_timetable_entries_copied_once
  on public.session_timetable_entries (workspace_id, copied_from_entry_id, copied_from_date, valid_from)
  where copied_from_entry_id is not null and retired_at is null;

-- restates 1074: 16 of 90 lines change
-- an entry, new (p_entry_id null, a copy naming the session it copies) or changed from the revision read; its sessions are remade in the same transaction.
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
    values (p_workspace_id, v_service.id, (p_entry ->> 'practitioner_id')::uuid, (p_entry ->> 'room_id')::uuid,
      (p_entry ->> 'course_series_id')::uuid, (p_entry ->> 'weekday')::int, (p_entry ->> 'starts_local')::time,
      coalesce((p_entry ->> 'duration_minutes')::int, v_service.duration_minutes),
      coalesce((p_entry ->> 'buffer_before_minutes')::int, 0), coalesce((p_entry ->> 'buffer_after_minutes')::int, 0),
      coalesce((p_entry ->> 'capacity')::int, v_service.usual_capacity), (p_entry ->> 'valid_from')::date,
      (p_entry ->> 'valid_until')::date, coalesce(p_entry ->> 'dst_policy', 'earlier'),
      (p_entry ->> 'copied_from_entry_id')::uuid, (p_entry ->> 'copied_from_date')::date)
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

select public.set_deskilo_schema_version(1095);
