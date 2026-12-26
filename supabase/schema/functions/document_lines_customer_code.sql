-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_customer_code(p_workspace_id uuid, p_customer_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(e ->> 'line_id', jsonb_build_object('code', c.code, 'kind', c.kind)), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   cross join lateral public.customer_item_code_for_line(p_workspace_id, p_customer_id, e ->> 'item_id', e ->> 'variant_id',
                                                         e #>> '{unit,code}') c
   where e ->> 'supply' = 'goods' and coalesce(e ->> 'line_id', '') <> ''
$function$
