-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_list_own(p_table text, p_data jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select not coalesce((p_data->>'built_in')::boolean, false) or coalesce(p_data->>'label', '') <> '' or p_data->>'retired_at' is not null
    or case p_table when 'expense_categories' then num_nonnulls(p_data->>'vat_rate_percent', p_data->>'deductible_percent') > 0
         else coalesce((p_data->>'end_of_month')::boolean, false) or coalesce(p_data->'clauses', '{}'::jsonb) <> '{}'::jsonb
           or num_nonnulls(p_data->>'discount_percent', p_data->>'late_penalty_rate', p_data->>'recovery_indemnity_minor') > 0 end;
$function$
