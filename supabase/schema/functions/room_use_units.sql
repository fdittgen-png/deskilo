-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.room_use_units(p_unit text, p_start timestamp with time zone, p_end timestamp with time zone, p_tz text, p_bound integer, p_gran text, p_half_minutes numeric)
 RETURNS integer
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with l as (
    select (p_start at time zone p_tz) as s, (p_end at time zone p_tz) as e
  ), d as (
    select g::timestamp as d0
      from l, generate_series(l.s::date::timestamp, (l.e - interval '1 second')::date::timestamp, interval '1 day') g
  )
  select case p_unit
    when 'hour' then greatest(1, ceil(extract(epoch from (p_end - p_start)) / 3600.0)::int)
    when 'day' then (select count(*)::int from d)
    when 'half_day' then case when p_gran = 'hours' then
      (select coalesce(sum(least(2, greatest(1, ceil(
          extract(epoch from (least(l.e, d.d0 + interval '1 day') - greatest(l.s, d.d0))) / 60.0
            / p_half_minutes)::int))), 0)::int from d, l)
    else
      (select count(*)::int from d, l, (values (0), (1)) sl(slot)
        where (sl.slot = 0 and l.s < d.d0 + make_interval(mins => p_bound) and l.e > d.d0)
           or (sl.slot = 1 and l.s < d.d0 + interval '1 day' and l.e > d.d0 + make_interval(mins => p_bound)))
    end
  end;
$function$
