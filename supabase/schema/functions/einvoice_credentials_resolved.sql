-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_credentials_resolved(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_row public.einvoice_credentials%rowtype;
  v_config jsonb := '{}'::jsonb;
  v_entry record;
  v_secret text;
begin
  select * into v_row from public.einvoice_credentials
    where workspace_id = p_workspace_id;
  if v_row.workspace_id is null then return null; end if;
  for v_entry in select key, value from jsonb_each(v_row.config) loop
    if v_entry.value = to_jsonb('vault'::text) then
      select decrypted_secret into v_secret from vault.decrypted_secrets
       where name = public.einvoice_secret_name(p_workspace_id, v_entry.key);
      v_config := v_config || jsonb_build_object(v_entry.key, coalesce(v_secret, ''));
    else
      v_config := v_config || jsonb_build_object(v_entry.key, v_entry.value);
    end if;
  end loop;
  return jsonb_build_object('provider', v_row.provider, 'config', v_config);
end;
$function$
