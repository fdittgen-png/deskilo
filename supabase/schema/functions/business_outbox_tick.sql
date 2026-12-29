-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_outbox_tick()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_cfg public.push_config;
  v_secret text;
begin
  if not exists (select 1 from public.business_outbox o where o.next_attempt_at <= now() and public.business_outbox_may_go(o.workspace_id, o.kind)
                    and (o.state = 'pending' or (o.state = 'sending' and o.lease_until < now()))) then
    return 'idle';
  end if;
  select * into v_cfg from public.push_config where id;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'deskilo_business_outbox_secret';
  if v_cfg.functions_url is null or nullif(v_secret, '') is null then
    return 'not_configured';
  end if;
  perform net.http_post(
    url := v_cfg.functions_url || '/business-outbox',
    headers := jsonb_build_object('Authorization', 'Bearer ' || v_cfg.anon_key, 'Content-Type', 'application/json',
                                  'x-deskilo-outbox-secret', v_secret),
    body := '{}'::jsonb);
  return 'posted';
end;
$function$
