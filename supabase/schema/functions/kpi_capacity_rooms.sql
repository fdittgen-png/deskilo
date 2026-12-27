-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_capacity_rooms(p_workspace_id uuid, p_level_id uuid, p_open tstzmultirange)
 RETURNS TABLE(office_id uuid, level_id uuid, used tstzmultirange)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.id, o.level_id,
         coalesce((select range_agg(tstzrange(r.starts_at, r.ends_at, '[)'))
                     from public.reservations r
                    where r.workspace_id = p_workspace_id and (r.office_id = o.id or r.level_id = o.level_id)
                      and r.status in ('reserved', 'checked_in', 'completed')), '{}'::tstzmultirange) * p_open
    from public.offices o
   where o.workspace_id = p_workspace_id and (p_level_id is null or o.level_id = p_level_id)
     and not exists (select 1 from public.desks d join public.seats s on s.desk_id = d.id where d.office_id = o.id)
$function$
