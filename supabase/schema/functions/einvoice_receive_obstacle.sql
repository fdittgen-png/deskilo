-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_obstacle(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_provider text;
  v_config jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery') then return 'feature_off'; end if;
  select c.provider, c.config into v_provider, v_config from public.einvoice_credentials c
   where c.workspace_id = p_workspace_id;
  if v_provider is distinct from 'fr_pa' then return 'provider'; end if;
  if exists (select 1 from unnest(array['base_url', 'token_url', 'client_id', 'client_secret']) f(key)
              where btrim(coalesce(v_config ->> f.key, '')) = '') then
    return 'incomplete';
  end if;
  return null;
end;
$function$
