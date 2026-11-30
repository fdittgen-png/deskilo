-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_lock_items(p_workspace_id uuid, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ids uuid[];
begin
  select array_agg(distinct public.stock_hu_uuid(x ->> 'item_id', 'item_id')) into v_ids from jsonb_array_elements(p_lines) x;
  perform 1 from public.services where id = any (v_ids) and workspace_id = p_workspace_id order by id for update;
end;
$function$
