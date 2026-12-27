-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.booking_floors(p_workspace_id uuid, p_bookings uuid[])
 RETURNS TABLE(reservation_id uuid, day date, floor_id uuid, latest boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with asked as materialized (
    select r.id, (r.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day, t.kind, t.place_id, t.latest
      from (select distinct b.id from unnest(p_bookings) b(id)) q
      join public.reservations r on r.id = q.id and r.workspace_id = p_workspace_id
      join public.workspaces w on w.id = r.workspace_id
      cross join lateral (
        select case when x.level_id is not null then 'level' when x.office_id is not null then 'office'
                    when x.desk_id is not null then 'desk' else 'seat' end as kind,
               coalesce(x.level_id, x.office_id, x.desk_id, x.seat_id) as place_id,
               row_number() over (order by x.recorded_at desc, x.id desc) = 1 as latest
          from (select h.level_id, h.office_id, h.desk_id, h.seat_id, h.recorded_at, h.id
                  from public.reservation_target_history h where h.reservation_id = r.id
                union all
                select r.level_id, r.office_id, r.desk_id, r.seat_id, r.created_at, r.id
                 where not exists (select 1 from public.reservation_target_history h where h.reservation_id = r.id)) x) t
  ), placed as materialized (
    -- each place is looked up once, however often it was booked
    select p.kind, p.place_id,
           coalesce((select c.id from public.place_chain(p.kind, p.place_id) c where c.kind = 'level'),
                    (select h.level_id from public.seat_history h
                      where h.workspace_id = p_workspace_id
                        and p.place_id = case p.kind when 'seat' then h.seat_id when 'desk' then h.desk_id when 'office' then h.office_id end
                      order by lower(h.valid) desc limit 1)) as floor_id
      from (select distinct a.kind, a.place_id from asked a where a.place_id is not null) p
  )
  select a.id, a.day, p.floor_id, a.latest
    from asked a left join placed p on p.kind = a.kind and p.place_id = a.place_id
$function$
