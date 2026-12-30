-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notice_answers()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_notice_deliveries;
  v_a public.session_notice_attempts;
  v_resp record;
  v_json jsonb;
  v_outcome text;
  v_detail text;
  v_count int := 0;
  v_failures jsonb := '[]'::jsonb;
begin
  for v_d in select * from public.session_notice_deliveries d where d.state = 'queued' order by d.id for update skip locked
  loop
    begin
      select * into v_a from public.session_notice_attempts a
       where a.delivery_id = v_d.id and a.outcome = 'queued' order by a.attempt desc limit 1;
      continue when v_a.id is null;
      select r.status_code, r.timed_out, r.content into v_resp from net._http_response r where r.id = v_a.net_request_id;
      v_json := null;
      if not found then
        -- pg_net keeps an answer for six hours; one not there after an hour will not come
        continue when v_a.at > now() - make_interval(hours => 1); -- real time: the sending by a provider
        v_outcome := 'unknown';
        v_detail := 'the push queue gave no answer within an hour; not sent again';
      elsif coalesce(v_resp.timed_out, false) or v_resp.status_code is null then
        v_outcome := 'unknown';
        v_detail := 'the push request timed out after it left; it may have reached the devices and is not sent again';
      elsif v_resp.status_code between 200 and 299 then
        begin
          v_json := v_resp.content::jsonb;
        exception when invalid_text_representation then
          v_json := null;
        end;
        if coalesce((v_json ->> 'sent')::int, 0) > 0 then
          v_outcome := 'provider_accepted';
          v_detail := 'the push service accepted it for at least one device; not proof of receipt';
        elsif coalesce((v_json ->> 'unknown')::int, 0) > 0 then
          v_outcome := 'unknown';
          v_detail := 'the push service gave no answer for a device; not sent again';
        elsif coalesce((v_json ->> 'retryable')::int, 0) > 0 then
          v_outcome := 'retryable';
          v_detail := 'the push service asked to try again later';
        elsif v_json ? 'devices' then
          v_outcome := 'failed';
          v_detail := 'no device could receive it';
        else
          v_outcome := 'unknown';
          v_detail := 'the push function answered without counts';
        end if;
      elsif v_resp.status_code = 429 or v_resp.status_code >= 500 then
        v_outcome := 'retryable';
        v_detail := 'the push request failed for now';
      else
        v_outcome := 'failed';
        v_detail := 'the push request was refused';
      end if;
      insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, net_request_id, detail)
      values (v_d.workspace_id, v_d.id, v_a.attempt, v_outcome, v_a.net_request_id, v_detail)
      on conflict (delivery_id, attempt, outcome) do nothing;
      update public.session_notice_deliveries
         set state = case when v_outcome <> 'retryable' then v_outcome
                          when v_a.attempt < 3 then 'retry' else 'failed' end,
             next_attempt_at = case when v_outcome = 'retryable' and v_a.attempt < 3
                                    then now() + make_interval(mins => 2 * v_a.attempt) end -- real time: the sending by a provider
       where id = v_d.id;
      v_count := v_count + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('notice_delivery', v_d.id::text, sqlstate);
    end;
  end loop;
  return jsonb_build_object('answered', v_count, 'failures', v_failures);
end;
$function$
