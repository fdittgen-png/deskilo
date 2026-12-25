-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_leaders_stand()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_s public.sessions;
  v_lead public.session_leaders;
  v_count int;
  v_last int;
  v_who uuid;
  -- whose place in the activity is asked: everybody who teaches when the class is given another service, else the one written
  v_all boolean := false;
  v_leader uuid;
begin
  if tg_table_name = 'sessions' then
    v_id := new.id;
    v_all := new.service_id is distinct from old.service_id;
  elsif tg_op = 'DELETE' then
    v_id := old.session_id;
  else
    v_id := new.session_id;
    if tg_op = 'INSERT' then
      v_leader := new.id;
    elsif (new.practitioner_id, new.role) is distinct from (old.practitioner_id, old.role) then
      v_leader := new.id;
    end if;
  end if;
  select * into v_s from public.sessions s where s.id = v_id;
  if v_s.id is null then
    return null;
  end if;
  select count(*), max(l.position) into v_count, v_last from public.session_leaders l where l.session_id = v_id;
  select * into v_lead from public.session_leaders l where l.session_id = v_id and l.position = 0;
  if v_lead.id is null or v_count <> v_last + 1 then
    perform public.refuse('DKO01', '{"reason": "leaders_order"}'::jsonb, 'a class has a lead, and its leaders follow without a hole');
  end if;
  if v_lead.practitioner_id <> v_s.practitioner_id or v_lead.engagement_id is distinct from v_s.engagement_id then
    perform public.refuse('DKO01', '{"reason": "lead_differs"}'::jsonb, 'the lead is the practitioner the session names');
  end if;
  if v_count = 1 or v_s.state in ('completed', 'cancelled', 'expired') then
    return null;
  end if;
  if exists (select 1 from public.services v where v.workspace_id = v_s.workspace_id and v.id = v_s.service_id
                                               and v.offered_as = 'appointment') then
    perform public.refuse('DKO01', '{"reason": "appointment_one_leader"}'::jsonb, 'an appointment is given by one person');
  end if;
  select l.practitioner_id into v_who from public.session_leaders l
   where l.session_id = v_id and l.position > 0 and l.role = 'teacher'
     and not exists (select 1 from public.session_practitioner_services ps
                      where ps.practitioner_id = l.practitioner_id and ps.service_id = v_s.service_id)
   order by l.position limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_service', 'practitioner_id', v_who),
      'a teacher gives the service');
  end if;
  -- a class that stands keeps who teaches it when the activity is narrowed later
  if v_all or v_leader is not null then
    select l.practitioner_id into v_who from public.session_leaders l
     where l.session_id = v_id and l.position > 0 and l.role = 'teacher' and (v_all or l.id = v_leader)
       and public.session_place_refusal(v_s.workspace_id, v_s.service_id, l.practitioner_id) is not null
     order by l.position limit 1;
    if v_who is not null then
      perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_activity', 'practitioner_id', v_who),
        'a teacher teaches in the activity of the class');
    end if;
  end if;
  if public.session_state_occupies(v_s.state) then
    perform public.session_leaders_lock(array(select l.practitioner_id from public.session_leaders l where l.session_id = v_id));
    -- a statement of its own after the lock: it sees what the one waited for left
    select l.practitioner_id into v_who from public.session_leaders l
     where l.session_id = v_id and l.position > 0
       and public.session_practitioner_taken(v_s.workspace_id, l.practitioner_id, v_s.occupied, v_id)
     order by l.position limit 1;
    if v_who is not null then
      perform public.refuse('DKO02', jsonb_build_object('reason', 'leader_taken', 'practitioner_id', v_who),
        'someone who leads the class is already taken then');
    end if;
  end if;
  return null;
end;
$function$
