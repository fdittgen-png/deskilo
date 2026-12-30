-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_generate_ahead()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e record;
  v_done int := 0;
  v_state text;
  v_detail text;
  v_workspace uuid;
begin
  for e in
    select t.id, t.workspace_id from public.session_timetable_entries t
     where t.retired_at is null and public.feature_effective(t.workspace_id, 'sessions') and not public.business_at_rest(t.workspace_id) and public.business_job_serves(t.workspace_id)
     order by t.workspace_id, t.id
  loop
    v_state := null;
    if e.workspace_id is distinct from v_workspace then
      v_workspace := e.workspace_id;
      perform public.session_timetable_lock(v_workspace);
      perform public.session_entries_lock(array(select t.id from public.session_timetable_entries t
                                                 where t.workspace_id = v_workspace and t.retired_at is null));
    end if;
    begin
      perform public.session_generate(e.id, public.session_horizon(e.workspace_id));
      v_done := v_done + 1;
    exception
      when sqlstate 'DKO01' or sqlstate 'DKO02' or sqlstate 'DKN01' or data_exception or integrity_constraint_violation
           or syntax_error_or_access_rule_violation or plpgsql_error or insufficient_resources or program_limit_exceeded
           or object_not_in_prerequisite_state or system_error or internal_error then
        get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    end;
    update public.session_timetable_entries
       set ahead_failure = case when v_state is null then null
                                else left(v_state || coalesce(' ' || nullif(v_detail, ''), ''), 200) end,
           ahead_failed_at = case when v_state is null then null else public.business_now(e.workspace_id) end
     where id = e.id
       and (ahead_failure is not null or v_state is not null);
  end loop;
  return v_done;
end;
$function$
