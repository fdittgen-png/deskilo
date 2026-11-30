-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_rate_percent_at(p_rate_id uuid, p_date date)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select f.percent from public.vat_rate_family(p_rate_id) f
      where f.active and f.valid_from <= p_date
        and (f.valid_to is null or f.valid_to > p_date)
      order by f.valid_from desc, (f.id = p_rate_id) desc
      limit 1),
    (select r.percent from public.vat_rates r where r.id = p_rate_id and r.active));
$function$
