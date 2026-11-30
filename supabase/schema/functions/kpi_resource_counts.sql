-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_resource_counts(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_level_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when count(*) = 0 then '{}'::jsonb
    else jsonb_build_object('resources', jsonb_object_agg(k.kind,
           jsonb_build_object('resources', k.n, 'reserved_hours', round(k.h, 2)))) end
    from (
      select s.resource_kind as kind, count(distinct s.id) as n,
             coalesce(sum(extract(epoch from (least(r.ends_at, p_to) - greatest(r.starts_at, p_from))) / 3600)
                      filter (where r.id is not null), 0) as h
        from public.seats s
        join public.desks d on d.id = s.desk_id
        join public.offices o on o.id = d.office_id
        left join public.reservations r
               on r.seat_id = s.id and r.status in ('reserved', 'checked_in', 'completed')
              and r.starts_at < p_to and r.ends_at > p_from
       where s.workspace_id = p_workspace_id and s.resource_kind <> 'seat'
         and (p_level_id is null or o.level_id = p_level_id)
       group by s.resource_kind) k;
$function$
