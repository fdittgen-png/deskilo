-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_place_name(p_line purchase_lines)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    case p_line.resource_kind
      when 'level' then (select lv.name from public.levels lv where lv.id = p_line.resource_id)
      when 'office' then (select o.name from public.offices o where o.id = p_line.resource_id)
      when 'desk' then (select d.name from public.desks d where d.id = p_line.resource_id)
      when 'seat' then (select s.name from public.seats s where s.id = p_line.resource_id)
    end,
    (select si.name from public.sites si where si.id = p_line.cost_site_id),
    '');
$function$
