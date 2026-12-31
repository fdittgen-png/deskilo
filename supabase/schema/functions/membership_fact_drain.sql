-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_drain()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.membership_fact_outbox;
  v_home record;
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
    for v_row in select * from public.membership_fact_outbox
                  where state = 'sent' order by asserted_at for update skip locked loop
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
          if v_row.last_attempt_at < now() - v_wait then
            update public.membership_fact_outbox set state = 'pending', outcome = 'no_answer'
             where event_id = v_row.event_id;
          end if;
          continue;
        end if;
        if v_code between 200 and 299 and v_outcome = 'duplicate'
           and public.federation_outcome_refused(v_first) then
          -- A retry of an event the receiver refused the first time: it
          -- stays refused, for the first reason, never delivered.
          update public.membership_fact_outbox
             set state = 'refused', outcome = v_first
           where event_id = v_row.event_id;
        elsif v_code between 200 and 299 then
          update public.membership_fact_outbox
             set state = 'delivered', delivered_at = now(), outcome = coalesce(v_outcome, 'delivered')
           where event_id = v_row.event_id;
        elsif v_code in (400, 409, 421, 422) then
          update public.membership_fact_outbox
             set state = 'refused', outcome = coalesce(v_outcome, 'http_' || v_code)
           where event_id = v_row.event_id;
        else
          update public.membership_fact_outbox
             set state = 'pending',
                 outcome = coalesce(v_outcome, case when coalesce(v_timed_out, false)
                                                    then 'timeout' else 'http_' || v_code end)
           where event_id = v_row.event_id;
        end if;
        perform public.membership_fact_answered(v_row.event_id);
        v_settled := v_settled + 1;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('membership_fact', v_row.event_id::text, sqlstate);
      end;
    end loop;
  end if;
  -- 2. what lapsed undelivered, and what can no longer matter
  update public.membership_fact_outbox set state = 'expired'
   where state in ('pending', 'sent') and valid_until <= now();
  delete from public.membership_fact_outbox
   where state in ('delivered', 'refused', 'expired') and valid_until <= now();
  -- 3. send
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    perform public.maintenance_run_keep('membership-fact-drain', v_started, v_settled, v_failures);
    return jsonb_build_object('settled', v_settled, 'sent', 0, 'transport', 'unavailable');
  end if;
  select * into v_home from public.membership_fact_home();
  for v_row in select * from public.membership_fact_outbox
                where state = 'pending' order by coalesce(last_attempt_at, asserted_at), asserted_at limit public.membership_fact_drain_batch() for update skip locked loop
    begin
      if v_row.target_installation_id is distinct from v_home.home_installation_id then
        update public.membership_fact_outbox set state = 'refused', outcome = 'home_changed'
         where event_id = v_row.event_id;
        continue;
      end if;
      begin
        v_headers := public.federation_envelope_headers('membership_fact',
          v_row.target_installation_id, v_row.event_id, '/federation-inbox', v_row.body);
      exception when sqlstate 'P0002' then
        update public.membership_fact_outbox set outcome = 'no_outbound_key', last_attempt_at = now()
         where event_id = v_row.event_id;
        continue;
      end;
      update public.membership_fact_outbox
         set state = 'sent', attempts = attempts + 1, last_attempt_at = now(),
             net_request_id = net.http_post(
               url := v_home.home_origin || '/functions/v1/federation-inbox',
               body := v_row.body,
               headers := v_headers || jsonb_build_object('Content-Type', 'application/json',
                                                          'apikey', v_home.home_key),
               timeout_milliseconds := 10000)
       where event_id = v_row.event_id;
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('membership_fact', v_row.event_id::text, sqlstate);
      -- its next turn comes after those that wait; a row that cannot be written at all keeps its place
      begin
        update public.membership_fact_outbox set last_attempt_at = now() where event_id = v_row.event_id;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;
  perform public.maintenance_run_keep('membership-fact-drain', v_started, v_settled + v_sent, v_failures);
  return jsonb_build_object('settled', v_settled, 'sent', v_sent);
end;
$function$
