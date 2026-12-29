-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_vat_id(p_workspace_id uuid, p_subject uuid, p_header jsonb, p_seller text, p_to text[])
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select n.vat_id from public.customer_vat_numbers_of(p_workspace_id, p_subject) n
    cross join (select case when count(distinct t) = 1 then min(t) end t from unnest(p_to) t where t <> p_seller and t <> '') o
    order by (p_header ->> 'buyer_vat_id' is not null and public.vies_vat_parts(n.vat_id, n.country) = public.vies_vat_parts(p_header ->> 'buyer_vat_id', n.country)) desc,
             n.country is not distinct from o.t desc, n.is_first desc, n.country collate "C" limit 1), '');
$function$
