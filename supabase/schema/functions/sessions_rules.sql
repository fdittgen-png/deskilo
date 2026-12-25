-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sessions_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_service public.services;
  v_placed boolean;
  v_chosen boolean := tg_op = 'INSERT';
  v_refusal text;
begin
  new.occupied := tstzrange(new.starts_at - make_interval(mins => new.buffer_before_minutes),
                            new.ends_at + make_interval(mins => new.buffer_after_minutes), '[)');
  select * into v_service from public.services s where s.id = new.service_id and s.workspace_id = new.workspace_id;
  if v_service.offered_as is null then
    raise exception 'a session is of a service offered as one' using errcode = 'DKO01', detail = 'service_not_offered';
  end if;
  if v_service.offered_as = 'appointment' and new.capacity <> 1 then
    raise exception 'an appointment holds one person' using errcode = 'DKO01', detail = 'appointment_capacity';
  end if;
  if new.room_id is null and v_service.offered_as = 'appointment' and coalesce(v_service.delivery, 'on_site') <> 'online' then
    raise exception 'an appointment on site has its room' using errcode = 'DKO01', detail = 'room_required';
  end if;
  if not exists (select 1 from public.session_practitioner_services ps
                  where ps.practitioner_id = new.practitioner_id and ps.service_id = new.service_id) then
    raise exception 'the practitioner gives this service' using errcode = 'DKO01', detail = 'practitioner_service';
  end if;
  -- asked when what was chosen is new, never when a session that stands is moved in time, called off or completed
  if not v_chosen then
    v_chosen := (new.service_id, new.practitioner_id, new.room_id) is distinct from (old.service_id, old.practitioner_id, old.room_id);
  end if;
  if v_chosen then
    v_refusal := public.session_place_refusal(new.workspace_id, new.service_id, new.practitioner_id, new.room_id,
      case when new.room_id is null then null
           when new.engagement_id is not null then array[new.engagement_id]
           -- several in force and none chosen yet: one that allows the room is enough
           else public.session_engagements_in_force(new.workspace_id, new.practitioner_id, new.service_id,
             (select (new.starts_at at time zone w.timezone)::date from public.workspaces w where w.id = new.workspace_id)) end);
    if v_refusal is not null then
      raise exception '%', case v_refusal
          when 'practitioner_activity' then 'the practitioner does not teach in this activity'
          when 'room_activity' then 'the room is not one of this activity'
          else 'the room is not one of the practitioner''s engagement' end using errcode = 'DKO02', detail = v_refusal;
    end if;
  end if;
  if public.session_state_occupies(new.state) then
    v_placed := tg_op = 'INSERT';
    if not v_placed then
      v_placed := (new.practitioner_id, new.occupied) is distinct from (old.practitioner_id, old.occupied)
                  or not public.session_state_occupies(old.state);
    end if;
    if v_placed then
      perform public.session_leaders_lock(array(select l.practitioner_id from public.session_leaders l where l.session_id = new.id)
                                          || new.practitioner_id);
    end if;
    if public.session_practitioner_taken(new.workspace_id, new.practitioner_id, new.occupied, new.id) then
      raise exception 'the practitioner is already taken then' using errcode = 'DKO02', detail = 'practitioner_taken';
    end if;
    -- Only the sessions are asked here, not session_room_taken: that one also counts the bookings of the room's place, and
    -- those are refused by session_shared_room_guard, after its lock and in its own words (DKO15). Asked here, they would
    -- be refused first as another class, and a timetable that skips a booked day would stop instead.
    if new.room_id is not null and exists (
         select 1 from public.sessions o
          where o.workspace_id = new.workspace_id and o.id <> new.id and o.room_id = new.room_id
            and public.session_state_occupies(o.state) and o.occupied && new.occupied) then
      raise exception 'the room is already taken then' using errcode = 'DKO02', detail = 'room_taken';
    end if;
  end if;
  return new;
end;
$function$
