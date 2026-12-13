-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notice_push(p_delivery_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_notice_deliveries;
  v_cfg public.push_config;
  v_attempt int;
  v_request bigint;
begin
  select * into v_d from public.session_notice_deliveries d where d.id = p_delivery_id for update;
  if v_d.id is null or v_d.channel <> 'push' or v_d.state not in ('pending', 'retry') then
    return;
  end if;
  v_attempt := v_d.attempts + 1;
  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is null then
    insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, detail)
    values (v_d.workspace_id, v_d.id, v_attempt, 'failed', 'push delivery is not configured on this installation');
    update public.session_notice_deliveries set state = 'failed', attempts = v_attempt, next_attempt_at = null
     where id = v_d.id;
    return;
  end if;
  begin
    v_request := net.http_post(
      url := v_cfg.functions_url || '/send-push',
      headers := public.push_delivery_headers(v_cfg.anon_key),
      body := jsonb_build_object('session_delivery_id', v_d.id),
      timeout_milliseconds := 5000);
    insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, net_request_id)
    values (v_d.workspace_id, v_d.id, v_attempt, 'queued', v_request);
    update public.session_notice_deliveries set state = 'queued', attempts = v_attempt, next_attempt_at = null
     where id = v_d.id;
  -- the request could not be queued: pg_net missing or refusing it (any other failure fails the minute's run, which
  -- leaves every notice as it was for the next one)
  exception when undefined_function or invalid_schema_name or raise_exception or invalid_parameter_value
                 or insufficient_privilege then
    insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, detail)
    values (v_d.workspace_id, v_d.id, v_attempt, 'failed', 'the push request could not be queued');
    update public.session_notice_deliveries
       set state = case when v_attempt < 3 then 'retry' else 'failed' end, attempts = v_attempt,
           next_attempt_at = case when v_attempt < 3 then now() + make_interval(mins => 2 * v_attempt) end
     where id = v_d.id;
  end;
end;
$function$
