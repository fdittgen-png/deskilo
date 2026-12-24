-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_missing(p_workspace_id uuid, p_lines jsonb)
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case when jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then array['lines']
    else (select coalesce(array_agg('line_' || t.i || '_' || part.name order by t.i, part.pos), '{}'::text[])
            from jsonb_array_elements(p_lines) with ordinality t(e, i)
           cross join (select public.document_lines_variants_open(p_workspace_id, p_lines) as names) open
           cross join lateral (values
             (1, 'description', t.e ->> 'description' is null),
             (2, 'quantity', t.e ->> 'quantity' is null),
             (3, 'unit_price', t.e ->> 'unit_price' is null),
             (4, 'item', t.e ->> 'supply' = 'goods' and t.e ->> 'item_id' is null),
             (5, 'variant', 'line_' || t.i || '_variant' = any (open.names)),
             (6, 'unit', t.e #>> '{unit,code}' is null)) part(pos, name, absent)
           where part.absent) end;
$function$
