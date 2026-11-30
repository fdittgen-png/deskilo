-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_filing_profile_at(p_workspace_id uuid, p_country text, p_day date)
 RETURNS vat_filing_profiles
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select p.* from public.vat_filing_profiles p
   where p.workspace_id = p_workspace_id and p.country_code = p_country and p.retired_at is null and p.valid_from <= p_day
   order by p.valid_from desc
   limit 1
$function$
