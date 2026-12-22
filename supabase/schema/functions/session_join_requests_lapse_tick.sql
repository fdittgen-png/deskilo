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
begin
  for v_r in select * from public.session_join_requests r
              where r.state = 'requested' and r.lapses_at <= now() order by r.lapses_at, r.id
  loop
    v_r := public.session_join_request_lock(v_r);
    continue when v_r.state <> 'requested';
    update public.session_join_requests set state = 'lapsed', decided_at = now() where id = v_r.id returning * into v_r;
    update public.session_join_requests set event_id = public.session_join_audit(v_r, null) where id = v_r.id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$function$
