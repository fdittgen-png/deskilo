-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_missing(p_lines jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then array['lines']
    else (select coalesce(array_agg('line_' || t.i || '_' || part.name order by t.i, part.pos), '{}'::text[])
            from jsonb_array_elements(p_lines) with ordinality t(e, i)
           cross join lateral (values
             (1, 'description', t.e ->> 'description' is null),
             (2, 'quantity', t.e ->> 'quantity' is null),
             (3, 'unit_price', t.e ->> 'unit_price' is null),
             (4, 'item', t.e ->> 'supply' = 'goods' and t.e ->> 'item_id' is null),
             (5, 'unit', t.e #>> '{unit,code}' is null)) part(pos, name, absent)
           where part.absent) end;
$function$
