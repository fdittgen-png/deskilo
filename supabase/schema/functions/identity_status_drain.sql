-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_drain()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.identity_status_outbox;
  v_target public.enrolled_installations;
  v_code int;
  v_content text;
  v_timed_out boolean;
  v_found int;
  v_outcome text;
  v_first text;
  v_wait interval := public.federation_answer_wait();
  v_headers jsonb;
  v_sent int := 0;
  v_settled int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- 1. the answers to earlier attempts
  if to_regclass('net._http_response') is not null then
    for v_row in select * from public.identity_status_outbox
                  where state = 'sent' order by issued_at for update skip locked loop
      begin
        execute 'select status_code, content, timed_out from net._http_response where id = $1'
          into v_code, v_content, v_timed_out using v_row.net_request_id;
        get diagnostics v_found = row_count;
        begin
          v_outcome := v_content::jsonb->>'outcome';
          v_first := v_content::jsonb->>'first_outcome';
        exception when others then
          v_outcome := null;
          v_first := null;
        end;
        if v_found = 0 then
          -- No answer yet; pg_net answers or times out well within a minute.
          if v_row.last_attempt_at < now() - v_wait then
            update public.identity_status_outbox set state = 'pending', outcome = 'no_answer'
             where event_id = v_row.event_id;
          end if;
          continue;
        end if;
        if v_code between 200 and 299 and v_outcome = 'duplicate'
           and public.federation_outcome_refused(v_first) then
          -- A retry of an event the receiver refused the first time: it
          -- stays refused, for the first reason, never delivered.
          update public.identity_status_outbox
             set state = 'refused', outcome = v_first
           where event_id = v_row.event_id;
        elsif v_code between 200 and 299 then
          update public.identity_status_outbox
             set state = 'delivered', delivered_at = now(), outcome = coalesce(v_outcome, 'delivered')
           where event_id = v_row.event_id;
        elsif v_code in (400, 409, 421, 422) then
          update public.identity_status_outbox
             set state = 'refused', outcome = coalesce(v_outcome, 'http_' || v_code)
           where event_id = v_row.event_id;
        else
          update public.identity_status_outbox
             set state = 'pending',
                 outcome = coalesce(v_outcome, case when coalesce(v_timed_out, false)
                                                    then 'timeout' else 'http_' || v_code end)
           where event_id = v_row.event_id;
        end if;
        v_settled := v_settled + 1;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('identity_status', v_row.event_id::text, sqlstate);
      end;
    end loop;
  end if;
  -- 2. what lapsed undelivered: every older assertion has lapsed with it
  update public.identity_status_outbox set state = 'expired'
   where state in ('pending', 'sent') and valid_until <= now();
  -- 3. send
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    perform public.maintenance_run_keep('identity-status-drain', v_started, v_settled, v_failures);
    return jsonb_build_object('settled', v_settled, 'sent', 0, 'transport', 'unavailable');
  end if;
  for v_row in select * from public.identity_status_outbox
                where state = 'pending' order by coalesce(last_attempt_at, issued_at), issued_at limit 200 for update skip locked loop
    begin
      select * into v_target from public.enrolled_installations
       where installation_id = v_row.target_installation_id;
      if not coalesce(v_target.enabled, false) then
        update public.identity_status_outbox set state = 'refused', outcome = 'target_revoked'
         where event_id = v_row.event_id;
        continue;
      end if;
      begin
        v_headers := public.federation_envelope_headers('identity_status',
          v_row.target_installation_id, v_row.event_id, '/federation-inbox', v_row.body);
      exception when sqlstate 'P0002' then
        update public.identity_status_outbox set outcome = 'no_outbound_key', last_attempt_at = now()
         where event_id = v_row.event_id;
        continue;
      end;
      update public.identity_status_outbox
         set state = 'sent', attempts = attempts + 1, last_attempt_at = now(),
             net_request_id = net.http_post(
               url := v_target.origin || '/functions/v1/federation-inbox',
               body := v_row.body,
               headers := v_headers || jsonb_build_object('Content-Type', 'application/json',
                                                          'apikey', v_target.publishable_key),
               timeout_milliseconds := 10000)
       where event_id = v_row.event_id;
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('identity_status', v_row.event_id::text, sqlstate);
      -- its next turn comes after those that wait; a row that cannot be written at all keeps its place
      begin
        update public.identity_status_outbox set last_attempt_at = now() where event_id = v_row.event_id;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;
  perform public.maintenance_run_keep('identity-status-drain', v_started, v_settled + v_sent, v_failures);
  return jsonb_build_object('settled', v_settled, 'sent', v_sent);
end;
$function$
