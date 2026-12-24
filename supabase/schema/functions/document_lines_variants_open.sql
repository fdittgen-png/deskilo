-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_variants_open(p_workspace_id uuid, p_lines jsonb)
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg('line_' || t.i || '_variant' order by t.i), '{}'::text[])
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) with ordinality t(e, i)
   where jsonb_typeof(t.e) = 'object' and t.e ->> 'supply' = 'goods' and nullif(t.e ->> 'variant_id', '') is null
     -- compared as text: the lines of an invoice may still hold an item id that is none
     and exists (select 1 from public.item_variants x
                  where x.workspace_id = p_workspace_id and x.item_id::text = lower(t.e ->> 'item_id') and x.active);
$function$
