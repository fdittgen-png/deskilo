-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_line_price_facts(p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(p_line ->> 'item_id', p_line ->> 'variant_id', p_line ->> 'service_id',
    p_line #>> '{unit,code}', p_line ->> 'unit_price', p_line ->> 'basis', p_line ->> 'base_quantity');
$function$
