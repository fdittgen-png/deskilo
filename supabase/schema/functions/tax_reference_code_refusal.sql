-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.tax_reference_code_refusal(p_domain text, p_value jsonb, p_stored jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_value ? 'currency' and p_value ->> 'currency' is distinct from p_stored ->> 'currency'
         and not exists (select 1 from public.currency_reference c where c.code = p_value ->> 'currency') then 'currency'
    when p_value ? 'time_zone' and p_value ->> 'time_zone' is distinct from p_stored ->> 'time_zone'
         and not exists (select 1 from pg_timezone_names z where z.name = p_value ->> 'time_zone') then 'time_zone'
    when p_value ? 'alias_of' and coalesce(p_value ->> 'alias_of', '') <> ''
         and p_value ->> 'alias_of' is distinct from p_stored ->> 'alias_of'
         and not exists (select 1 from public.tax_reference t
                          where t.domain = 'country' and t.country = upper(p_value ->> 'alias_of')) then 'country'
  end
$function$
