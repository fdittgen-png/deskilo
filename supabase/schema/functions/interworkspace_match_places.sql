-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_match_places(p_payload jsonb, p_purchase_order_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_object_agg(x.e ->> 'id', l.id), '{}') from jsonb_array_elements(p_payload -> 'lines') with ordinality x(e, i)
    join public.purchase_order_lines l on l.order_id = p_purchase_order_id and l.line_no = x.i;
$function$
