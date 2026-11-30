-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reminder_queue_push(p_intent_id uuid, p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cfg public.push_config;
  v_ws uuid;
  v_request bigint;
begin
  select workspace_id into v_ws from public.reminder_intents where id = p_intent_id;
  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is null then
    insert into public.reminder_attempts (workspace_id, intent_id, channel, outcome, detail)
    values (v_ws, p_intent_id, 'push', 'failed', 'push delivery is not configured on this installation');
    update public.reminder_intents set status = 'failed'
     where id = p_intent_id and status = 'prepared';
    return;
  end if;
  begin
    v_request := net.http_post(
      url := v_cfg.functions_url || '/send-push',
      headers := public.push_delivery_headers(v_cfg.anon_key),
      body := jsonb_build_object('event_id', p_event_id),
      timeout_milliseconds := 5000);
    insert into public.reminder_attempts (workspace_id, intent_id, channel, outcome, net_request_id)
    values (v_ws, p_intent_id, 'push', 'queued', v_request);
    update public.reminder_intents set status = 'queued'
     where id = p_intent_id and status = 'prepared';
  exception when others then
    insert into public.reminder_attempts (workspace_id, intent_id, channel, outcome, detail)
    values (v_ws, p_intent_id, 'push', 'failed', 'the push request could not be queued');
    update public.reminder_intents set status = 'failed'
     where id = p_intent_id and status = 'prepared';
  end;
end $function$
