-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_product_row(p_table text, r jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_table
    when 'credit_products' then jsonb_build_object('kind', 'session_pass', 'name', r ->> 'name', 'unit', 'half_day',
      'sessions', (r ->> 'half_days')::int, 'price_minor', (r ->> 'price_cents')::bigint, 'active', (r ->> 'active')::boolean,
      'validity_rule', case when r ->> 'validity_months' is null then 'none' else 'months' end,
      'validity_months', (r ->> 'validity_months')::int)
    when 'packages' then jsonb_build_object('kind', 'session_pass', 'name', r ->> 'name', 'unit', 'half_day',
      'sessions', (r ->> 'days')::int * 2, 'price_minor', (r ->> 'price_cents')::bigint, 'active', (r ->> 'active')::boolean,
      'validity_rule', 'calendar_month')
    else jsonb_build_object('kind', 'single_session', 'name', r ->> 'name', 'unit', r ->> 'unit', 'sessions', 1,
      'price_minor', (r ->> 'price_cents')::bigint, 'active', (r ->> 'active')::boolean, 'validity_rule', 'none') end
$function$
