-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_valid_until(p_p session_entitlement_products, p_from date)
 RETURNS date
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_p.validity_rule
    when 'days' then p_from + p_p.validity_days - 1
    when 'months' then (p_from + make_interval(months => p_p.validity_months))::date - 1
    when 'calendar_month' then (date_trunc('month', p_from) + make_interval(months => 1))::date - 1
  end
$function$
