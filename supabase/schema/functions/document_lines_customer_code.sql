-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_customer_code(p_workspace_id uuid, p_customer_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(e ->> 'line_id', x.code), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   cross join lateral (
      select jsonb_build_object('code', c.code, 'kind', c.kind) as code
        from public.customer_item_codes c
       where c.workspace_id = p_workspace_id and c.customer_id = p_customer_id and c.preferred and c.active
         and c.item_id::text = e ->> 'item_id' and c.variant_id::text is not distinct from nullif(e ->> 'variant_id', '')
         and (c.unit is null or c.unit = e #>> '{unit,code}')
       order by c.unit nulls last limit 1) x
   where e ->> 'supply' = 'goods' and coalesce(e ->> 'line_id', '') <> ''
$function$
