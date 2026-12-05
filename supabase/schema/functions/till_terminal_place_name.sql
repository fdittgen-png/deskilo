-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_place_name(p_ws uuid, p_kind text, p_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case p_kind
    when 'seat' then (select s.name from public.seats s where s.workspace_id = p_ws and s.id = p_id)
    when 'desk' then (select d.name from public.desks d where d.workspace_id = p_ws and d.id = p_id)
    when 'office' then (select o.name from public.offices o where o.workspace_id = p_ws and o.id = p_id)
    when 'level' then (select l.name from public.levels l where l.workspace_id = p_ws and l.id = p_id)
  end
$function$
