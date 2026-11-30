-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.maintenance_tick(p_job text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_cfg public.push_config;
  v_secret text;
begin
  select * into v_cfg from public.push_config where id;
  select decrypted_secret into v_secret from vault.decrypted_secrets
   where name = 'deskilo_maintenance_secret';
  if v_cfg.functions_url is null or nullif(v_secret, '') is null then
    raise notice 'maintenance not configured: the functions URL or the Vault secret deskilo_maintenance_secret is missing';
    return 'not_configured';
  end if;
  perform net.http_post(
    url := v_cfg.functions_url || '/maintenance',
    headers := jsonb_build_object(
      'Authorization', 'Bearer ' || v_cfg.anon_key,
      'Content-Type', 'application/json',
      'x-deskilo-maintenance-secret', v_secret),
    body := jsonb_build_object('job', p_job));
  return 'posted';
end;
$function$
