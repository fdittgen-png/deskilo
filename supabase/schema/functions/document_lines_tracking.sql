-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_tracking(p_workspace_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(e ->> 'line_id', jsonb_strip_nulls(jsonb_build_object(
           'mode', x.p #>> '{tracking,value}', 'tag_mode', x.p #>> '{tag_mode,value}',
           'source', x.p #>> '{tracking,source}', 'group', x.p #>> '{tracking,group}'))), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
    join public.services s on s.workspace_id = p_workspace_id and s.id::text = e ->> 'item_id' and s.stockable
   cross join lateral (select public.item_effective_core(s.id) -> 'parameters' as p) x
   where e ->> 'supply' = 'goods' and coalesce(e ->> 'line_id', '') <> ''
$function$
