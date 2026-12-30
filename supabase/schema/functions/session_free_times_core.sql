-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_free_times_core(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_day date)
 RETURNS TABLE(practitioner_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone, rank integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_t record;
  v_zone text;
  v_rules jsonb;
  v_earliest timestamptz;
  v_latest timestamptz;
  v_rank int := 0;
  p record;
  v_open tstzmultirange;
  v_opens tstzmultirange[];
  v_rooms uuid[];
  v_span tstzrange;
  v_wall timestamp;
  w record;
  v_end timestamptz;
  v_occ tstzrange;
begin
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null or p_day is null then
    return;
  end if;
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = p_workspace_id;
  v_rules := public.session_booking_rules(p_workspace_id, p_service_id);
  v_earliest := public.business_now(p_workspace_id) + make_interval(mins => (v_rules ->> 'closes_minutes')::int);
  v_latest := public.business_now(p_workspace_id) + make_interval(days => (v_rules ->> 'opens_days')::int);
  for p in
    select sp.id
      from public.session_practitioners sp
      join public.session_practitioner_services ps on ps.practitioner_id = sp.id and ps.service_id = p_service_id
     where sp.workspace_id = p_workspace_id and sp.retired_at is null
       and (p_practitioner_id is null or sp.id = p_practitioner_id)
     order by lower(sp.display_name), sp.id
  loop
    v_rank := v_rank + 1;
    -- where and when they can give it, by engagement and room: read once for the day, never per start time
    select array_agg(x.open_hours), array_agg(x.room_id) into v_opens, v_rooms
      from public.session_service_places(p_workspace_id, p_service_id, p.id, p_day) x;
    select range_agg(u.span) into v_open from unnest(v_opens) o(hours) cross join lateral unnest(o.hours) u(span);
    for v_span in select u from unnest(v_open) u order by lower(u) loop
      -- on the step from the span's start, in wall time: a skipped wall time is not offered, a repeated one once
      v_wall := lower(v_span) at time zone v_zone;
      loop
        select * into w from public.session_wall_instant(v_wall::date, v_wall::time, v_zone, 'earlier');
        v_end := w.instant + make_interval(mins => v_t.duration_minutes);
        exit when v_end > upper(v_span) or v_wall::date > p_day;
        if w.note is distinct from 'gap' and w.instant >= lower(v_span)
           and w.instant >= v_earliest and w.instant <= v_latest then
          v_occ := tstzrange(w.instant - make_interval(mins => v_t.buffer_before),
                             v_end + make_interval(mins => v_t.buffer_after), '[)');
          if not public.session_practitioner_taken(p_workspace_id, p.id, v_occ)
             -- one and the same engagement allows the hour and a room that is free (no room: given online)
             and exists (select 1 from (select distinct x.room_id from unnest(v_opens, v_rooms) x(hours, room_id)
                                         where x.hours @> tstzrange(w.instant, v_end, '[)')) r
                          where r.room_id is null
                             or not public.session_room_taken(p_workspace_id, r.room_id, v_occ, null, p.id,
                                                              tstzrange(w.instant, v_end, '[)'))) then
            practitioner_id := p.id;
            starts_at := w.instant;
            ends_at := v_end;
            rank := v_rank;
            return next;
          end if;
        end if;
        v_wall := v_wall + make_interval(mins => v_t.step);
      end loop;
    end loop;
  end loop;
end;
$function$
