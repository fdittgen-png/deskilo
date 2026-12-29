-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_movements(p_workspace_id uuid, p_kind text, p_lines jsonb)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct public.goods_first_left(p_workspace_id, (e ->> 'source_movement_id')::uuid)
    from jsonb_array_elements(p_lines) e
    left join public.stock_reversals r on p_kind = 'correction' and r.workspace_id = p_workspace_id
     and r.movement_id = (e ->> 'source_movement_id')::uuid and r.goods_again
   where r.id is not null or p_kind = 'customer' and e -> 'again' = 'true'::jsonb;
$function$
