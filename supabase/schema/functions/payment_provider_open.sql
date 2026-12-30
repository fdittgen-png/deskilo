-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_provider_open(p_workspace_id uuid, p_provider text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not public.workspace_has_chosen_date(p_workspace_id)
      or exists (select 1 from public.payment_credentials c
                  where c.workspace_id = p_workspace_id and c.provider = p_provider
                    and case p_provider
                          when 'stripe' then c.config ->> 'secret_key' ~ '^(sk|rk)_test_'
                          when 'mollie' then c.config ->> 'api_key' ~ '^test_'
                          when 'wero' then c.config ->> 'api_key' ~ '^test_'
                          -- without a word of its own the server decides, and may mean the live one
                          when 'paypal' then c.config ->> 'env' <> 'live' end)
$function$
