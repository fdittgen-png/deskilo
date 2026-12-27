-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_promised(p_spec jsonb, p_row jsonb, p_missing jsonb, p_tables jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(bool_and(case
      when m = 'place' and p_row->>'place' is not null then exists (select 1 from public.floor_plan_rows(p_tables->'floor_plan') f where f.key = p_row->>'place')
      when p_spec->'refs' ? m and coalesce(p_row->m, 'null') not in ('null', '[]') then not exists (
        select 1 from jsonb_path_query(p_row->m, 'strict $.**') j(v) where jsonb_typeof(j.v) = 'string' and not exists (
          select 1 from jsonb_array_elements(case when jsonb_typeof(p_tables->(p_spec->'refs'->m->>0)) = 'array' then p_tables->(p_spec->'refs'->m->>0) else '[]'::jsonb end) e
           where e.value->>'row_key' = j.v #>> '{}'))
      -- the unit of goods that come along is told by the goods
      when m = 'unit' and p_spec->>'table' = 'item_units' then exists (select 1 from jsonb_array_elements(coalesce(p_tables->'services', '[]'::jsonb)) e
        where e.value->>'row_key' = p_row->>'item' and e.value->>'inventory_unit' = p_row->>'base')
      when p_spec->'units' ? m then exists (select 1 from jsonb_array_elements(coalesce(p_tables->'workspace_units', '[]'::jsonb)) e where e.value->>'code' = p_row->>m)
      else false end), true)
    from jsonb_array_elements_text(p_missing) m where p_spec->'must' ? m;
$function$
