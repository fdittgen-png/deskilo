-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_credentials_resolved(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_row public.counter_tse_connections;
  v_out jsonb;
  v_key text;
  v_secret text;
begin
  select * into v_row from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_row.workspace_id is null then return null; end if;
  v_out := jsonb_build_object('provider', v_row.provider, 'tss_id', v_row.tss_id, 'environment', v_row.environment);
  foreach v_key in array public.counter_tse_secret_keys() loop
    select decrypted_secret into v_secret from vault.decrypted_secrets
     where name = public.counter_tse_secret_name(p_workspace_id, v_key);
    v_out := v_out || jsonb_build_object(v_key, coalesce(v_secret, ''));
  end loop;
  return v_out;
end;
$function$
