-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_sent_back(p_movement_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(r.quantity - (select coalesce(sum(k.quantity), 0) from public.stock_reversals k
                                     where k.workspace_id = r.workspace_id and k.source_movement_id = r.movement_id)), 0)
    from public.stock_reversals r join public.stock_movements m on m.id = r.source_movement_id and m.workspace_id = r.workspace_id
   where m.id = p_movement_id;
$function$
