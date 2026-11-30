-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_test_check(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_environment text;
  v_row public.payment_credentials;
  v_key text;
  v_mode text;
  v_providers jsonb := '[]'::jsonb;
begin
  if not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner of this workspace tests its online payments'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'onlinePayments') then
    raise exception 'online payments are switched off in this workspace'
      using errcode = '42501';
  end if;
  select environment into v_environment from public.workspaces where id = p_workspace_id;

  for v_row in
    select * from public.payment_credentials
     where workspace_id = p_workspace_id order by provider
  loop
    if v_row.provider = 'paypal' then
      v_mode := case coalesce(v_row.config->>'env', '')
                  when 'live' then 'live'
                  when 'sandbox' then 'test'
                  else 'installation' end;
    else
      v_key := coalesce(case v_row.provider when 'stripe' then v_row.config->>'secret_key'
                                            else v_row.config->>'api_key' end, '');
      v_mode := case
        when v_key = '' then 'installation'
        when v_row.provider = 'stripe' and v_key ~ '^(sk|rk)_test_' then 'test'
        when v_row.provider = 'stripe' and v_key ~ '^(sk|rk)_live_' then 'live'
        when v_row.provider <> 'stripe' and v_key ~ '^test_' then 'test'
        when v_row.provider <> 'stripe' and v_key ~ '^live_' then 'live'
        else 'unknown' end;
    end if;
    v_providers := v_providers || jsonb_build_array(
      jsonb_build_object('provider', v_row.provider, 'mode', v_mode));
  end loop;

  return jsonb_build_object(
    'charged', false,
    'takes_payments', coalesce(v_environment, 'dev') = 'prod',
    'providers', v_providers,
    'verdict', case
      when jsonb_array_length(v_providers) = 0 then 'no_provider'
      when exists (select 1 from jsonb_array_elements(v_providers) p
                    where p->>'mode' = 'live') then 'live_keys'
      when not exists (select 1 from jsonb_array_elements(v_providers) p
                        where p->>'mode' <> 'test') then 'test_keys'
      else 'unverified' end);
end;
$function$
