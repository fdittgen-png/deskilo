-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_leaders_given(p_workspace_id uuid, p_service_id uuid, p_leaders jsonb, p_lead text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_max int := (public.setting_value(p_workspace_id, 'sessions.max_leaders') #>> '{}')::int;
  v_leaders jsonb;
  v_who text;
begin
  if jsonb_typeof(p_leaders) is distinct from 'array'
     or exists (select 1 from jsonb_array_elements(p_leaders) x
                 where jsonb_typeof(x) <> 'object' or coalesce(x ->> 'role', '') not in ('teacher', 'organiser')
                    or coalesce(x ->> 'practitioner_id', '') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$') then
    perform public.refuse('DKO01', '{"reason": "leaders_malformed"}'::jsonb, 'a leader is a practitioner and what they do');
  end if;
  select jsonb_agg(jsonb_build_object('practitioner_id', (x ->> 'practitioner_id')::uuid, 'role', x ->> 'role') order by o)
    into v_leaders from jsonb_array_elements(p_leaders) with ordinality y(x, o);
  if v_leaders -> 0 ->> 'role' is distinct from 'teacher' then
    perform public.refuse('DKO01', '{"reason": "lead_not_teacher"}'::jsonb, 'the first of the leaders is a teacher');
  end if;
  if p_lead is not null and v_leaders -> 0 ->> 'practitioner_id' <> lower(p_lead) then
    perform public.refuse('DKO01', '{"reason": "lead_differs"}'::jsonb, 'the lead is the practitioner named');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) x group by 1 having count(*) > 1 limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_twice', 'practitioner_id', v_who), 'nobody leads a class twice');
  end if;
  if jsonb_array_length(v_leaders) > v_max then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'too_many_leaders', 'max', v_max), 'fewer people lead a class here');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) with ordinality y(x, o)
   where not exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id
                        and p.id = (x ->> 'practitioner_id')::uuid and p.retired_at is null)
   order by o limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_not_active', 'practitioner_id', v_who),
      'a leader is a practitioner of this business');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) with ordinality y(x, o)
   where x ->> 'role' = 'teacher'
     and not exists (select 1 from public.session_practitioner_services ps
                      where ps.practitioner_id = (x ->> 'practitioner_id')::uuid and ps.service_id = p_service_id)
   order by o limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_service', 'practitioner_id', v_who),
      'a teacher gives the service');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) with ordinality y(x, o)
   where x ->> 'role' = 'teacher'
     and public.session_place_refusal(p_workspace_id, p_service_id, (x ->> 'practitioner_id')::uuid) is not null
   order by o limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_activity', 'practitioner_id', v_who),
      'a teacher teaches in the activity of the class');
  end if;
  return v_leaders;
end;
$function$
