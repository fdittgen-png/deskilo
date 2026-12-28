-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_rate_had(p_rate_id uuid, p_day date, p_percent numeric)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(public.vat_rate_percent_at(p_rate_id, p_day) = p_percent, false)
      or exists (select 1 from public.vat_rate_family(p_rate_id) f
                  where f.active and f.percent = p_percent and f.valid_from <= p_day and (f.valid_to is null or f.valid_to >= p_day))
$function$
