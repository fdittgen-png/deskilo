-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.clear_einvoice_credentials(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_old record;
begin
  if not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  select c.provider, c.config into v_old from public.einvoice_credentials c
   where c.workspace_id = p_workspace_id;
  delete from vault.secrets
   where name like public.einvoice_secret_name(p_workspace_id, '') || '%';
  update public.einvoice_receive_states set receiving = false, lease_token = null, lease_until = null
   where workspace_id = p_workspace_id;
  delete from public.einvoice_credentials where workspace_id = p_workspace_id;
  -- #3914 -- what was cleared, by the names of its keys; nothing stored,
  -- nothing to record.
  if found then
    perform public.record_credential_change(p_workspace_id, 'einvoice', v_old.provider,
      array(select jsonb_object_keys(coalesce(v_old.config, '{}'::jsonb))), 'clear');
  end if;
end;
$function$
