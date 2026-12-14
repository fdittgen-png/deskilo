-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_appointment_once(p_workspace_id uuid, p_request_id uuid, p_service_id uuid, p_practitioner_id uuid, p_starts_at timestamp with time zone, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_zone text;
  v_t record;
  f record;
  r record;
  v_s public.sessions;
  v_b public.session_bookings;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if p_request_id is null or p_service_id is null or p_starts_at is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', 'appointment', auth.uid(), p_service_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at,
                  p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this service is not booked as an appointment');
  end if;
  <<practitioners>>
  for f in
    select x.practitioner_id, x.starts_at, x.ends_at
      from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id,
                                          (p_starts_at at time zone v_zone)::date) x
     where x.starts_at = p_starts_at
     order by x.rank
  loop
    for r in
      select rm.id, rm.name from public.session_rooms rm join public.services s on s.workspace_id = rm.workspace_id and s.id = p_service_id
       where rm.workspace_id = p_workspace_id and rm.retired_at is null and coalesce(s.delivery, 'on_site') <> 'online'
         and (s.room_kind is null or lower(btrim(rm.kind)) = lower(btrim(s.room_kind)))
      union all
      select null::uuid, null::text from public.services s
       where s.workspace_id = p_workspace_id and s.id = p_service_id and s.delivery = 'online'
      order by 2 nulls first, 1
    loop
      begin
        insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                                     buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin, state)
        values (p_workspace_id, p_service_id, f.practitioner_id, r.id, f.starts_at, f.ends_at, v_t.buffer_before,
                v_t.buffer_after, tstzrange(f.starts_at, f.starts_at, '[)'), 1, 'appointment', 'scheduled')
        returning * into v_s;
        exit practitioners;
      exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
        -- taken meanwhile (another booking committed first, or a place booking holds the room): the next one
        v_s := null;
      end;
    end loop;
  end loop;
  if v_s.id is null then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'taken',
      'next', public.session_next_free_times(p_workspace_id, p_service_id, p_practitioner_id, p_starts_at, 5)),
      'this time is not free');
  end if;
  v_b := public.session_book_core(p_workspace_id, v_s.id, p_member_id, false);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id, 'state', v_b.state,
    'session_id', v_s.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id, 'starts_at', v_s.starts_at,
    'ends_at', v_s.ends_at, 'rule_version', v_b.rule_version, 'cancel_deadline', v_b.cancel_deadline, 'replayed', false));
end;
$function$
