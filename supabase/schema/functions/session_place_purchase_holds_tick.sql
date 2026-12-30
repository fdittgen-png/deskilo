-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_purchase_holds_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_lapsed int := 0;
  v_failed int := 0;
  v_started timestamptz := clock_timestamp(); -- real time: how long the job took
  v_failures jsonb := '[]'::jsonb;
begin
  for v_id in select d.id from public.session_place_purchases d where d.state = 'held' and d.hold_until <= public.business_job_now() and public.business_job_serves(d.workspace_id)
               order by d.hold_until, d.id
  loop
    -- each hold in its own block: one that cannot be let go stays held for the next minute's run and never keeps the
    -- holds of other people, or of other businesses, from ending
    begin
      if public.session_place_purchase_lapse(v_id, false) then
        v_lapsed := v_lapsed + 1;
      end if;
    -- a refusal (every DK code), a broken constraint or a value that does not fit belongs to this hold alone. A deadlock
    -- or a server short of memory is no fault of the hold: it ends the run, and the next minute tries them all again
    exception when sqlstate 'DK000' or plpgsql_error or integrity_constraint_violation or data_exception
                or insufficient_privilege then
      v_failed := v_failed + 1;
      v_failures := v_failures || public.maintenance_failure('place_purchase', v_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('class-purchase-holds', v_started, v_lapsed, v_failures);
  return jsonb_build_object('holds_lapsed', v_lapsed, 'holds_failed', v_failed);
end;
$function$
