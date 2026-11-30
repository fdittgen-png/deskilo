-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_tax_rate_at(p_rate_id uuid, p_on date)
 RETURNS vat_rates
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive lineage(id) as (
    select r.id from public.vat_rates r where r.id = p_rate_id
    union
    select r.id from public.vat_rates r join lineage l on r.supersedes_id = l.id or r.id = (select x.supersedes_id from public.vat_rates x where x.id = l.id)
  )
  select v.* from public.vat_rates v
   where v.id in (select id from lineage)
     and (p_on is null or (v.valid_from <= p_on and (v.valid_to is null or p_on <= v.valid_to)))
   order by (v.id = p_rate_id) desc, v.valid_from desc
   limit 1;
$function$
