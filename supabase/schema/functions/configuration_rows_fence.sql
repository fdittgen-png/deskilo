-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_fence(p_tables jsonb, p_table text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when public.configuration_rows_keyed(p_tables->p_table) and p_tables->p_table <> '[]'::jsonb
    then jsonb_set(p_tables, array[p_table], (select jsonb_agg(e.value - 'price_cents' - 'price_minor' - 'offer_fees_cents' - 'fee_cents' order by e.ordinality)
                                                from jsonb_array_elements(p_tables->p_table) with ordinality e))
    else p_tables - p_table end;
$function$
