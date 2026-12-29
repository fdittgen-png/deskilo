-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_tick()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_cfg public.push_config;
  v_secret text;
begin
  if not exists (select 1 from public.einvoice_receive_states s
                  where s.receiving and not public.business_at_rest(s.workspace_id) and public.einvoice_receive_obstacle(s.workspace_id) is null) then
    return 'idle';
  end if;
  select * into v_cfg from public.push_config where id;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'deskilo_einvoice_receive_secret';
  if v_cfg.functions_url is null or nullif(v_secret, '') is null then return 'not_configured'; end if;
  perform net.http_post(
    url := v_cfg.functions_url || '/receive-e-invoice',
    headers := jsonb_build_object(
      'Authorization', 'Bearer ' || v_cfg.anon_key,
      'Content-Type', 'application/json',
      'x-deskilo-receive-secret', v_secret),
    body := '{}'::jsonb);
  return 'posted';
end;
$function$
