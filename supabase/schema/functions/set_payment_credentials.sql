-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_payment_credentials(p_workspace_id uuid, p_provider text, p_config jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_clean jsonb;
  v_stored_before boolean;
begin
  if not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'not the owner of this workspace' using errcode = 'DKN01';
  end if;
  if p_provider not in ('paypal','stripe','mollie','wero') then
    raise exception 'unknown provider' using errcode = '22023';
  end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into v_clean
    from jsonb_each(coalesce(p_config, '{}'::jsonb))
    where value is not null and trim(both '"' from value::text) <> '';
  if v_clean = '{}'::jsonb then return; end if;
  perform public.require_feature(p_workspace_id, 'onlinePayments');

  v_stored_before := exists (select 1 from public.payment_credentials
                              where workspace_id = p_workspace_id and provider = p_provider);
  insert into public.payment_credentials (workspace_id, provider, config, updated_at)
  values (p_workspace_id, p_provider, v_clean, now())
  on conflict (workspace_id, provider)
    do update set config = public.payment_credentials.config || v_clean,
                  updated_at = now();
  -- #3914 -- the names of the keys, never their values.
  perform public.record_credential_change(p_workspace_id, 'payment', p_provider,
    array(select jsonb_object_keys(v_clean)),
    case when v_stored_before then 'replace' else 'set' end);
end;
$function$
