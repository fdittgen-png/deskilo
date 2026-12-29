-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_movement_pieces_left(p_workspace_id uuid, p_movement_id uuid)
 RETURNS TABLE(unit_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select mu.unit_id from public.stock_movements m
    join public.stock_movement_units mu on mu.movement_id = m.id
    join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id and tu.location_id = m.to_location_id
   where m.workspace_id = p_workspace_id and m.id = p_movement_id
     and not exists (select 1 from public.stock_reversals r join public.stock_movement_units ru on ru.movement_id = r.movement_id
                      where r.workspace_id = p_workspace_id and r.source_movement_id = m.id and ru.unit_id = mu.unit_id);
$function$
