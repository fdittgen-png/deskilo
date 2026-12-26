-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_require_own_account(p_workspace_id uuid, p_provider text, p_config jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_old jsonb;
  v_provider text;
  v_after jsonb;
begin
  select c.config, c.provider into v_old, v_provider from public.einvoice_credentials c
   where c.workspace_id = p_workspace_id for update;
  if exists (select 1 from jsonb_each(p_config) n
              where starts_with(n.key, 'customer_') and n.value is distinct from v_old -> n.key) then
    perform public.require_feature(p_workspace_id, 'einvoiceCustomerDelivery');
  end if;
  if coalesce(p_provider, v_provider) is distinct from 'fr_pa' then return; end if;
  v_after := coalesce(v_old, '{}'::jsonb) || p_config;
  -- a stored secret stays only while the connection stays at its addresses, as set_einvoice_credentials keeps it
  if not p_config ? 'client_secret' and v_after ? 'client_secret' and not exists (
       select 1 from jsonb_each(p_config) n
        where n.key ~ '^(customer_)?(endpoint|base_url|token_url|login_url)(_uat|_dev)?$' and n.value is distinct from v_old -> n.key) then
    v_after := v_after || jsonb_build_object('client_secret',
      public.einvoice_credentials_resolved(p_workspace_id) -> 'config' ->> 'client_secret');
  elsif not p_config ? 'client_secret' then
    return;
  end if;
  -- before the look: whoever saves the same account at this moment is seen, or waits until this save stands
  perform pg_advisory_xact_lock(hashtextextended('einvoice-account:' || coalesce(
    public.einvoice_account_address(v_after ->> 'base_url') || E'\n' || btrim(v_after ->> 'client_id'), ''), 0));
  if exists (select 1 from public.einvoice_same_account(
               p_workspace_id, v_after ->> 'base_url', v_after ->> 'client_id', v_after ->> 'client_secret')) then
    raise exception 'this account already serves another business' using errcode = 'DKI15', detail = 'account_taken';
  end if;
end;
$function$
