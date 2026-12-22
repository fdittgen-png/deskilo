-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_line_prices(p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(e ->> 'line_id', jsonb_strip_nulls(jsonb_build_object(
           'source', coalesce(e ->> 'price_source',
                              case when coalesce(e ->> 'item_id', e ->> 'service_id') is null then 'none' else 'manual' end),
           'list_unit_price', e -> 'list_unit_price', 'discount_percent', e -> 'discount_percent',
           'agreed_from', e -> 'agreed_from', 'negotiated_unit_price', e -> 'negotiated_unit_price'))), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   where jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null;
$function$
