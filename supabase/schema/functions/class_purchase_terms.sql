-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_purchase_terms(p_pp session_place_purchases)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.class_withdrawal_terms(x.market, x.day, (e.product ->> 'sessions')::int)
         || jsonb_build_object('market', x.market, 'purchased_on', x.day)
    from public.session_entitlements e,
         lateral (select upper(coalesce(nullif(i.parties #>> '{seller,country}', ''), w.country_code, '')) as market,
                         (coalesce(p_pp.happened_at, p_pp.created_datetime) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day
                    from public.invoices i join public.workspaces w on w.id = i.workspace_id
                   where i.id = p_pp.invoice_id) x
   where e.id = p_pp.entitlement_id
$function$
