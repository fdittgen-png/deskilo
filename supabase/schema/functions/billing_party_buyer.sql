-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_party_buyer(p_workspace uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'courtesy', b.courtesy, 'first_name', b.first_name, 'last_name', b.last_name,
           'company', b.company, 'street', b.street, 'postal_code', b.postal_code, 'city', b.city,
           'subdivision', b.subdivision, 'country_code', b.country_code, 'vat_id', b.vat_id,
           'legal_id', b.legal_id, 'email', b.email, 'phone', b.phone,
           'display_name', coalesce(nullif(b.company, ''), btrim(b.first_name || ' ' || b.last_name)))
    from public.billing_parties b
   where b.member_id = p_subject and b.workspace_id = p_workspace;
$function$
