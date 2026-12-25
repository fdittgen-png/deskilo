-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_einvoice_credentials(p_workspace_id uuid, p_config jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_clean jsonb;
  v_stored jsonb := '{}'::jsonb;
  v_provider text;
  v_entry record;
  v_old jsonb;
  v_key text;
begin
  if not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into v_clean
    from jsonb_each(coalesce(p_config, '{}'::jsonb))
    where value is not null and trim(both '"' from value::text) <> '';
  if v_clean = '{}'::jsonb then return; end if;

  -- #2358 — the connector is a column, never a config value.
  v_provider := v_clean ->> 'provider';
  v_clean := v_clean - 'provider';
  if v_provider is not null and v_provider not in
       ('generic', 'peppol', 'fr_pa', 'it_sdi', 'pl_ksef', 'ro_efactura', 'es_verifactu') then
    raise exception 'unknown e-invoice provider %', v_provider
      using errcode = '22023';
  end if;

  perform public.einvoice_require_own_account(p_workspace_id, v_provider, v_clean);
  for v_entry in select key, value from jsonb_each(v_clean) loop
    if public.einvoice_config_is_secret(v_entry.key) then
      v_stored := v_stored || jsonb_build_object(v_entry.key,
        public.einvoice_store_secret(p_workspace_id, v_entry.key,
                                     v_entry.value #>> '{}'));
    else
      v_stored := v_stored || jsonb_build_object(v_entry.key, v_entry.value);
    end if;
  end loop;

  -- A connection moved to another host keeps no secret it was not sent
  -- with: the secrets are entered again for the new host.
  select config into v_old from public.einvoice_credentials where workspace_id = p_workspace_id for update;
  if v_old is not null and exists (
       select 1 from jsonb_each(v_stored) n
        where n.key ~ '^(customer_)?(endpoint|base_url|token_url|login_url)(_uat|_dev)?$'
          and n.value is distinct from v_old -> n.key) then
    for v_key in select key from jsonb_each(v_old) loop
      if public.einvoice_config_is_secret(v_key) and not (v_stored ? v_key) then
        delete from vault.secrets where name = public.einvoice_secret_name(p_workspace_id, v_key);
        update public.einvoice_credentials set config = config - v_key where workspace_id = p_workspace_id;
      end if;
    end loop;
  end if;
  insert into public.einvoice_credentials
    (workspace_id, provider, config, updated_at)
  values (p_workspace_id, coalesce(v_provider, 'generic'), v_stored, now())
  on conflict (workspace_id) do update
    set config = public.einvoice_credentials.config || v_stored,
        provider = coalesce(v_provider, public.einvoice_credentials.provider),
        updated_at = now();
  -- #3914 -- the names of the keys, never their values.
  perform public.record_credential_change(p_workspace_id, 'einvoice',
    (select c.provider from public.einvoice_credentials c where c.workspace_id = p_workspace_id),
    array(select jsonb_object_keys(v_clean)),
    case when v_old is not null then 'replace' else 'set' end);
end;
$function$
