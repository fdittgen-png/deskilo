-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_card(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('name', c.card ->> 'legal_name', 'country', c.card ->> 'country_code',
           'tax_number', coalesce(nullif(c.card ->> 'vat_id', ''), c.card ->> 'legal_id'),
           'environment', public.business_environment(p_workspace_id), 'origin', public.instance_own_origin(),
           'installation_id', public.installation_id(),
           'trade_business_id', (select t.trade_business_id from public.trade_businesses t where t.workspace_id = p_workspace_id))
    from (select public.business_card_of(p_workspace_id) as card) c
$function$
