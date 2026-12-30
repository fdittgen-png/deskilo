-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_appointment_missing(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_best int := 0;
  v_rank int;
  s record;
begin
  for s in
    select sv.id, sv.delivery, sv.room_kind,
           array(select p.id from public.session_practitioner_services ps
                   join public.session_practitioners p on p.id = ps.practitioner_id and p.retired_at is null
                  where ps.service_id = sv.id and p.workspace_id = p_workspace_id) as people
      from public.services sv
     where sv.workspace_id = p_workspace_id and sv.offered_as = 'appointment' and sv.active and sv.duration_minutes is not null
  loop
    v_rank := case
      when cardinality(s.people) = 0 then 1
      when not exists (select 1 from public.session_practitioner_hours h where h.practitioner_id = any (s.people) and h.available)
           and not exists (select 1 from public.session_practitioner_engagements e
                             join public.session_practitioner_engagement_hours eh on eh.engagement_id = e.id
                            where e.practitioner_id = any (s.people)) then 2
      when s.delivery is distinct from 'online'
           and not exists (select 1 from public.session_rooms r
                            where r.workspace_id = p_workspace_id and r.retired_at is null
                              and (s.room_kind is null or lower(btrim(r.kind)) = lower(btrim(s.room_kind)))) then 3
      when jsonb_array_length(public.session_next_free_times(p_workspace_id, s.id, null, public.business_now(p_workspace_id), 1)) = 0 then 4
      else 5 end;
    v_best := greatest(v_best, v_rank);
    exit when v_best = 5;
  end loop;
  return (array['no_service', 'nobody_offers', 'no_hours', 'no_room', 'nothing_free', null])[v_best + 1];
end;
$function$
