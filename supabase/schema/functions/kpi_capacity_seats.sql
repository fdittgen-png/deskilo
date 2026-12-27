-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_capacity_seats(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_level_id uuid, p_covered tstzmultirange, p_open tstzmultirange)
 RETURNS TABLE(seat_id uuid, open_time tstzmultirange, offered tstzmultirange, reserved tstzmultirange, raw_hours numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with scope as (
    select h.seat_id, h.desk_id, h.office_id, h.level_id,
           tstzmultirange(h.valid) * p_covered as held,
           case when h.blocked_from is null then '{}'::tstzmultirange
                else tstzmultirange(tstzrange(h.blocked_from, h.blocked_to, '[)'))
           end as blocked
      from public.seat_history h
     where h.workspace_id = p_workspace_id
       and h.valid && tstzrange(p_from, p_to, '[)')
       and (p_level_id is null or h.level_id = p_level_id)
  ), targets as (
    select r.starts_at, r.ends_at,
           case when t.reservation_id is null then r.seat_id else t.seat_id end as seat_id,
           case when t.reservation_id is null then r.desk_id else t.desk_id end as desk_id,
           case when t.reservation_id is null then r.office_id else t.office_id end as office_id,
           case when t.reservation_id is null then r.level_id else t.level_id end as level_id
      from public.reservations r
      left join lateral (
        select x.reservation_id, x.seat_id, x.desk_id, x.office_id, x.level_id
          from public.reservation_target_history x
         where x.reservation_id = r.id
         order by x.recorded_at desc, x.id desc limit 1) t on true
     where r.workspace_id = p_workspace_id
       and r.status in ('reserved', 'checked_in', 'completed')
       and r.starts_at < p_to and r.ends_at > p_from
  ), bound as (
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held as rng
      from targets tg
      join scope sc on tg.seat_id = sc.seat_id
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.desk_id = sc.desk_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.office_id = sc.office_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
       and not coalesce(tg.desk_id = sc.desk_id, false)
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.level_id = sc.level_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
       and not coalesce(tg.desk_id = sc.desk_id, false)
       and not coalesce(tg.office_id = sc.office_id, false)
  ), per_seat as (
    select sc.seat_id,
           range_agg(p_open * sc.held) as open_time,
           range_agg((p_open * sc.held) - sc.blocked) as offered
      from scope sc
     group by sc.seat_id
  ), bound_seat as (
    select b.seat_id, range_agg(b.rng) as reserved,
           sum(public.kpi_multirange_hours(b.rng)) as raw_hours
      from bound b
     group by b.seat_id
  ), measured as (
    select p.seat_id, p.open_time, p.offered,
           coalesce(bs.reserved, '{}'::tstzmultirange) as reserved,
           coalesce(bs.raw_hours, 0) as raw_hours
      from per_seat p
      left join bound_seat bs on bs.seat_id = p.seat_id
  )
  select m.seat_id, m.open_time, m.offered, m.reserved, m.raw_hours from measured m
$function$
