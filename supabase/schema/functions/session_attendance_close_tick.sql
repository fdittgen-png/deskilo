-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_attendance_close_tick()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_b public.session_bookings;
  v_cost text;
  v_closed int := 0;
  v_started timestamptz := clock_timestamp(); -- real time: how long the job took
  v_failures jsonb := '[]'::jsonb;
begin
  for v_s in
    select s.* from public.sessions s
     where s.state = 'scheduled' and s.ends_at < (select public.business_job_now())
       and s.ends_at + public.session_setting_minutes(s.workspace_id, 'sessions.attendance_close_minutes') < public.business_job_now() and public.business_job_serves(s.workspace_id)
     order by s.ends_at, s.id
     for update skip locked
  loop
    begin
      for v_b in
        select * from public.session_bookings b
         where b.session_id = v_s.id and b.state in ('booked', 'held', 'no_show')
         order by b.id for update
      loop
        select r.rules ->> 'no_show_cost' into v_cost from public.session_rule_versions r
         where r.workspace_id = v_s.workspace_id and r.service_id = v_s.service_id and r.version = v_b.rule_version;
        update public.session_bookings set state = 'no_show', held_until = null where id = v_b.id;
        if coalesce(v_cost, 'credit') = 'nothing' then
          perform public.session_entitlement_give_back(v_s.workspace_id, v_b.id);
        end if;
      end loop;
      update public.sessions set state = 'completed' where id = v_s.id;
      v_closed := v_closed + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('session', v_s.id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('session-attendance', v_started, v_closed, v_failures);
  return v_closed;
end;
$function$
