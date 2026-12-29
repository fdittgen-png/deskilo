-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_by_origin(p_server uuid, p_table text, p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select jsonb_build_object('found', true, 'business_id', o.workspace_id, 'table', o.table_name, 'id', o.record_id)
       from public.business_moves m
       join public.record_origins o on o.move_id = m.id and o.workspace_id = m.workspace_id
      where m.from_server = p_server and o.table_name = p_table and o.record_id = p_id
      limit 1),
    '{"found": false}'::jsonb)
$function$
