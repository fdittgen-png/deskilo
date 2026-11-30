-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_credentials_status(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb := '{}'::jsonb;
  v_row public.payment_credentials;
  v_public jsonb;
  v_secret_keys text[];
begin
  if not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  for v_row in
    select * from public.payment_credentials where workspace_id = p_workspace_id
  loop
    -- non-secret fields, echoed back
    select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into v_public
      from jsonb_each(v_row.config)
      where not public.payment_config_is_secret(key);
    -- names of the secret fields that are set
    select coalesce(array_agg(key), array[]::text[]) into v_secret_keys
      from jsonb_object_keys(v_row.config) key
      where public.payment_config_is_secret(key);
    v_result := v_result || jsonb_build_object(
      v_row.provider,
      jsonb_build_object(
        'configured', true,
        'public', v_public,
        'secret_keys', to_jsonb(v_secret_keys)
      )
    );
  end loop;
  return v_result;
end;
$function$
