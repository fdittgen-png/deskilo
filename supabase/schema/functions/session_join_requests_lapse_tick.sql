-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_requests_lapse_tick()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_join_requests;
  v_count int := 0;
  v_id uuid;
  v_started timestamptz := clock_timestamp(); -- real time: how long the job took
  v_failures jsonb := '[]'::jsonb;
begin
  for v_r in select * from public.session_join_requests r
              where r.state = 'requested' and r.lapses_at <= public.business_job_now() and public.business_job_serves(r.workspace_id) order by r.lapses_at, r.id
  loop
    v_id := v_r.id;
    begin
      v_r := public.session_join_request_lock(v_r);
      continue when v_r.state <> 'requested';
      update public.session_join_requests set state = 'lapsed', decided_at = public.business_now(v_r.workspace_id) where id = v_r.id returning * into v_r;
      update public.session_join_requests set event_id = public.session_join_audit(v_r, null) where id = v_r.id;
      v_count := v_count + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('join_request', v_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('session-join-requests', v_started, v_count, v_failures);
  return v_count;
end;
$function$
