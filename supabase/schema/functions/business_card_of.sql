-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_card_of(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'legal_name', w.name,
           'street', coalesce(nullif(w.street, ''), coalesce(w.address, '')),
           'postal_code', coalesce(w.postal_code, ''),
           'city', coalesce(w.city, ''),
           'country_code', coalesce(w.country_code, ''),
           'vat_id', coalesce(w.vat_id, ''),
           'legal_id', coalesce(w.legal_id, ''),
           'currency', w.currency_code,
           'charges_vat', public.workspace_charges_vat(w.id))
    from public.workspaces w where w.id = p_workspace_id
$function$
