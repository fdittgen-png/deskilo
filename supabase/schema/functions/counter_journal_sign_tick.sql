-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_sign_tick()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_cfg public.push_config;
  v_secret text;
begin
  if not exists (select 1 from public.counter_journal_entries e where e.signature = '' and not public.business_at_rest(e.workspace_id)) then
    return 'nothing_to_sign';
  end if;
  select * into v_cfg from public.push_config where id;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'deskilo_counter_journal_secret';
  if v_cfg.functions_url is null or nullif(v_secret, '') is null then
    raise notice 'till journal signer not configured: the functions URL or the Vault secret deskilo_counter_journal_secret is missing';
    return 'not_configured';
  end if;
  perform net.http_post(
    url := v_cfg.functions_url || '/counter-journal-sign',
    headers := jsonb_build_object('Authorization', 'Bearer ' || v_cfg.anon_key, 'Content-Type', 'application/json',
                                  'x-deskilo-journal-secret', v_secret),
    body := '{}'::jsonb);
  return 'posted';
end;
$function$
