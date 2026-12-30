-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_report_v1(p_workspace_id uuid, p_request_id uuid, p_kind text, p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  v_person uuid := public.absence_person(p_workspace_id, v_me, p_member_id);
  v_done jsonb;
  v_today date;
  v_id uuid;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_report', md5(concat_ws('|', v_me, v_person)));
  if v_done is not null then
    return public.absence_replay(v_done, p_kind);
  end if;
  if p_kind is null or p_kind not in ('leave', 'sick', 'other') then
    perform public.refuse('DKO19', '{"reason": "kind"}'::jsonb, 'an absence is leave, sick or other');
  end if;
  perform public.session_timetable_lock(p_workspace_id);
  select (public.business_now(p_workspace_id) at time zone w.timezone)::date into v_today from public.workspaces w where w.id = p_workspace_id;
  insert into public.member_absences (workspace_id, member_id, kind, state, starts_at, first_day, review_on, asked_by)
  values (p_workspace_id, v_person, p_kind, 'in_force', public.business_now(p_workspace_id), v_today,
          public.absence_next_open_day(p_workspace_id, v_today), v_me)
  returning id into v_id;
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(v_id));
end;
$function$
