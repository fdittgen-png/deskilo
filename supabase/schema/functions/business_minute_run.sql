-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_minute_run(p_workspace_id uuid, p_minute timestamp with time zone, p_at timestamp with time zone, p_stops boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  j record;
  v_at timestamptz;
  v_n integer;
  v_left record;
  v_made jsonb := '{}';
  v_code text;
  v_message text;
  v_detail text;
begin
  for j in select o.* from public.business_minute_jobs() o where public.business_minute_on(p_minute, o.every, o.minute) = p_minute order by o.place loop
    v_at := p_at + j.place * make_interval(secs => 0.001);
    begin
      perform public.business_clock_remember(p_workspace_id, v_at);
      perform set_config('deskilo.job_business', p_workspace_id::text, true), set_config('deskilo.job_failures', '', true);
      v_n := public.business_minute_job(j.job);
      if p_stops then
        -- The run of the server writes a failure down and goes on. Here there is one business, and its day has to stop.
        select f.e ->> 'item' as item, coalesce(f.e ->> 'code', f.e ->> 'reason') as reason into v_left
          from jsonb_array_elements(coalesce(nullif(current_setting('deskilo.job_failures', true), ''), '[]')::jsonb) f(e) limit 1;
        if v_left.item is null and j.job = 'deskilo-session-room-hire' then
          select r.kind as item, case when r.code in ('refused', 'server_fault') then coalesce(r.detail, r.code) else r.code end as reason into v_left from public.billing_refusals r
           where r.workspace_id = p_workspace_id and r.member_id is null and r.kind = 'room_hire' order by r.last_at desc limit 1;
        end if;
        if v_left.item is not null then raise exception 'the job stopped: % %', v_left.item, v_left.reason using errcode = 'DKT06', detail = jsonb_build_object('reason', v_left.reason)::text; end if;
      end if;
      if v_n > 0 then v_made := v_made || jsonb_build_object(j.job, v_n); end if;
    exception when others then
      if public.billing_run_collided(sqlstate) or public.maintenance_run_ends(sqlstate) then raise; end if;
      get stacked diagnostics v_code = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail;
      if p_stops then
        perform public.refuse('DKT06', jsonb_build_object('reason', 'minute_job', 'job', j.job, 'place', j.place, 'at', v_at, 'code', v_code, 'own', case when v_code = 'DKT06' and v_detail like '{%' then v_detail::jsonb ->> 'reason' end), v_message);
      end if;
      raise log 'the job % of the business % is left to the next minute (%)', j.job, p_workspace_id, v_code;
    end;
  end loop;
  perform set_config('deskilo.job_business', '', true), set_config('deskilo.job_failures', '', true);
  return v_made;
end
$function$
