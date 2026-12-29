-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reconcile_reminder_attempts()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a record;
  v_resp record;
  v_outcome text;
  v_detail text;
  v_count int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_a in
    select a.* from public.reminder_attempts a
     where a.outcome = 'queued'
       and not exists (select 1 from public.reminder_attempts b
                        where b.intent_id = a.intent_id and b.channel = a.channel
                          and b.outcome <> 'queued' and b.at >= a.at)
     order by a.at
     for update skip locked
  loop
    begin
      select r.status_code, r.timed_out, r.error_msg, r.content into v_resp
        from net._http_response r where r.id = v_a.net_request_id;
      if not found then
        if v_a.at > now() - make_interval(hours => 1) then continue; end if;
        v_outcome := 'unknown';
        v_detail := 'the push queue gave no answer within an hour';
      elsif v_resp.status_code = 202 then
        v_outcome := 'unknown';
        v_detail := 'the push request was accepted; device delivery is not disclosed';
      elsif v_resp.status_code between 200 and 299
            and coalesce(v_resp.content, '') ~ '"sent"\s*:\s*[1-9]' then
        v_outcome := 'provider_accepted';
        v_detail := 'the push service accepted it for at least one device; not proof of receipt';
      elsif v_resp.status_code between 200 and 299 then
        v_outcome := 'failed';
        v_detail := 'no device could receive it';
      else
        v_outcome := 'failed';
        v_detail := 'the push request failed';
      end if;
      insert into public.reminder_attempts (workspace_id, intent_id, channel, outcome, net_request_id, detail)
      values (v_a.workspace_id, v_a.intent_id, v_a.channel, v_outcome, v_a.net_request_id, v_detail);
      update public.reminder_intents set status = v_outcome
       where id = v_a.intent_id and status in ('prepared', 'queued');
      v_count := v_count + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('reminder_attempt', v_a.id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('reminder-reconcile', v_started, v_count, v_failures);
  return v_count;
end $function$
