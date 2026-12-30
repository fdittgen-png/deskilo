-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_class_missing(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_best int := 0;
  v_rank int;
begin
  for v_rank in
    select case when public.session_places_taken(s.id) >= s.capacity then 1
                when not exists (select 1 from public.session_practitioners p
                                  where p.id = s.practitioner_id and p.retired_at is null) then 2
                when sv.delivery is distinct from 'online'
                     and not exists (select 1 from public.session_rooms r where r.id = s.room_id and r.retired_at is null) then 3
                else 4 end
      from public.services sv
     cross join lateral (select public.session_booking_rules(p_workspace_id, sv.id) as v offset 0) rules
      join public.sessions s on s.workspace_id = sv.workspace_id and s.service_id = sv.id
     where sv.workspace_id = p_workspace_id and s.state = 'scheduled' and s.origin <> 'appointment'
       and public.business_now(p_workspace_id) >= s.starts_at - make_interval(days => (rules.v ->> 'opens_days')::int)
       and public.business_now(p_workspace_id) < s.starts_at - make_interval(mins => (rules.v ->> 'closes_minutes')::int)
       and not (s.left_course_booked and s.course_series_id is null and s.offered_price_minor is null
                and coalesce(sv.price_cents, 0) > 0)
  loop
    v_best := greatest(v_best, v_rank);
    exit when v_best = 4;
  end loop;
  return (array['no_class', 'class_full', 'no_teacher', 'no_room', null])[v_best + 1];
end;
$function$
