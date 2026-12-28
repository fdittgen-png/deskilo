-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_vat_numbers_of(p_workspace_id uuid, p_subject uuid)
 RETURNS TABLE(id uuid, vat_id text, country text, is_first boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with own as (select btrim(b ->> 'vat_id') v, public.eu_country_code(public.vies_vat_parts(b ->> 'vat_id', b ->> 'country') ->> 'country') c
                 from public.standalone_invoice_buyer(p_workspace_id, p_subject) b)
  select null::uuid, o.v, o.c, true from own o where o.v <> ''
  union all
  select n.id, n.vat_id, n.country, false from public.customer_vat_numbers n
   where n.workspace_id = p_workspace_id and n.member_id = p_subject and not exists (select 1 from own o where o.v <> '' and o.c = n.country);
$function$
