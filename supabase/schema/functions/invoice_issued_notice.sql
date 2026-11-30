-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issued_notice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event uuid;
  v_cfg public.push_config;
  v_request bigint;
begin
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (new.workspace_id, 'invoice_issued', 'created', new.issuer_member_id, new.member_id,
          jsonb_build_object('invoice_id', new.id, 'number', new.number,
                             'amount_cents', new.total_cents, 'currency', new.currency),
          'applied')
  on conflict ((payload ->> 'invoice_id')) where type = 'invoice_issued' do nothing
  returning id into v_event;
  if v_event is null then return new; end if;

  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is null then
    insert into public.invoice_issue_notices (workspace_id, invoice_id, event_id, push_outcome, detail)
    values (new.workspace_id, new.id, v_event, 'failed', 'push delivery is not configured on this installation');
    return new;
  end if;
  begin
    v_request := net.http_post(
      url := v_cfg.functions_url || '/send-push',
      headers := public.push_delivery_headers(v_cfg.anon_key),
      body := jsonb_build_object('event_id', v_event),
      timeout_milliseconds := 5000);
    insert into public.invoice_issue_notices (workspace_id, invoice_id, event_id, push_outcome, net_request_id)
    values (new.workspace_id, new.id, v_event, 'queued', v_request);
  exception when others then
    insert into public.invoice_issue_notices (workspace_id, invoice_id, event_id, push_outcome, detail)
    values (new.workspace_id, new.id, v_event, 'failed', 'the push request could not be queued');
  end;
  return new;
end;
$function$
