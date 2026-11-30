-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_store_secret(p_connection_id uuid, p_key text, p_value text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_name text := public.accounting_secret_name(p_connection_id, p_key);
  v_id uuid;
begin
  if p_key !~ '^[a-z_]{1,40}$' then
    raise exception 'unknown credential key' using errcode = '22023';
  end if;
  select id into v_id from vault.secrets where name = v_name;
  if coalesce(p_value, '') = '' then
    delete from vault.secrets where id = v_id;
  elsif v_id is null then
    perform vault.create_secret(p_value, v_name, 'DesKilo accounting connection credential');
  else
    perform vault.update_secret(v_id, p_value);
  end if;
end;
$function$
