-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_store_secret(p_workspace_id uuid, p_key text, p_value text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_name text := public.einvoice_secret_name(p_workspace_id, p_key);
  v_id uuid;
begin
  select id into v_id from vault.secrets where name = v_name;
  if v_id is null then
    perform vault.create_secret(p_value, v_name, 'DesKilo e-invoice credential');
  else
    perform vault.update_secret(v_id, p_value);
  end if;
  return to_jsonb('vault'::text);
end;
$function$
