-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_reconciliation_tick()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_cfg public.push_config;
  v_secret text;
  v_outcome text;
begin
  delete from public.payment_reconciliation_runs
   where finished_at < now() - public.payment_reconciliation_retention();
  select * into v_cfg from public.push_config where id;
  select decrypted_secret into v_secret from vault.decrypted_secrets
   where name = 'deskilo_payment_reconcile_secret';
  if v_cfg.functions_url is null or nullif(v_secret, '') is null then
    raise notice 'payment reconciliation not configured: the functions URL or the Vault secret deskilo_payment_reconcile_secret is missing';
    v_outcome := 'not_configured';
  else
    perform net.http_post(
      url := v_cfg.functions_url || '/payment-reconcile',
      headers := jsonb_build_object(
        'Authorization', 'Bearer ' || v_cfg.anon_key,
        'Content-Type', 'application/json',
        'x-deskilo-reconcile-secret', v_secret),
      body := '{}'::jsonb);
    v_outcome := 'posted';
  end if;
  insert into public.payment_reconciliation_schedule (id, last_tick_at, last_tick_outcome)
  values (true, now(), v_outcome)
  on conflict (id) do update set last_tick_at = now(), last_tick_outcome = v_outcome;
  return v_outcome;
end;
$function$
