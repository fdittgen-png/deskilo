-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_holds_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_lapsed int := 0;
  v_started timestamptz := clock_timestamp(); -- real time: how long the job took
  v_failures jsonb := '[]'::jsonb;
begin
  for v_id in select d.id from public.session_deposits d where d.state = 'held' and d.hold_until <= public.business_job_now() and public.business_job_serves(d.workspace_id) order by d.hold_until, d.id
  loop
    begin
      if public.session_deposit_lapse(v_id) then
        v_lapsed := v_lapsed + 1;
      end if;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('deposit', v_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('session-deposit-holds', v_started, v_lapsed, v_failures);
  return jsonb_build_object('holds_lapsed', v_lapsed);
end;
$function$
