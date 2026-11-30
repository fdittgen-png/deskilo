-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_status(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.einvoice_credentials%rowtype;
  v_public jsonb;
  v_secrets text[];
begin
  if not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  select * into v_row from public.einvoice_credentials
    where workspace_id = p_workspace_id;
  if v_row.workspace_id is null then
    return jsonb_build_object('configured', false, 'provider', 'generic',
      'fields', '{}'::jsonb, 'secrets_set', '[]'::jsonb);
  end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into v_public
    from jsonb_each(v_row.config)
    where not public.einvoice_config_is_secret(key);
  select coalesce(array_agg(key), '{}') into v_secrets
    from jsonb_each(v_row.config)
    where public.einvoice_config_is_secret(key);
  return jsonb_build_object(
    'configured', true,
    'provider', v_row.provider,
    'fields', v_public,
    'secrets_set', to_jsonb(v_secrets));
end;
$function$
