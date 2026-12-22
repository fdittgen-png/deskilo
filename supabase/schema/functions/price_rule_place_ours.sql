-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.price_rule_place_ours(p_workspace_id uuid, p_kind text, p_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(case p_kind
    when 'level' then exists (select 1 from public.levels x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'office' then exists (select 1 from public.offices x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'desk' then exists (select 1 from public.desks x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'seat' then exists (select 1 from public.seats x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'session_room' then exists (select 1 from public.session_rooms x where x.id = p_id and x.workspace_id = p_workspace_id)
  end, false)
$function$
