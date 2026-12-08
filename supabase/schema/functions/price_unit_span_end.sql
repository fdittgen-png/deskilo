-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.price_unit_span_end(p_unit text, p_from timestamp with time zone, p_n integer, p_tz text, p_rules jsonb)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_bound int := coalesce((p_rules->>'half_boundary_minutes')::int, 720);
  v_half numeric := greatest(1, coalesce((p_rules->>'half_day_hours')::int, 4)) * 60.0;
  v_s timestamp := p_from at time zone p_tz;
  v_end timestamptz;
begin
  if not public.price_unit_known(p_unit) or p_from is null or p_n is null or p_n < 1 or p_n > 1000
     or p_unit in ('flat', 'session') or (p_unit = 'half_day' and p_n > 120) then
    return null;
  end if;
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
  if p_unit = 'hour' then return p_from + make_interval(hours => p_n); end if;
  if p_unit = 'day' then return (v_s::date + p_n)::timestamp at time zone p_tz; end if;
  if p_unit = 'week' then return (v_s::date + 7 * p_n)::timestamp at time zone p_tz; end if;
  if p_unit = 'month' then return (v_s + make_interval(months => p_n)) at time zone p_tz; end if;
  if p_unit = 'year' then return (v_s + make_interval(months => 12 * p_n)) at time zone p_tz; end if;
  -- half_day: the count only grows at a candidate end, so the first candidate holding n is the end
  select c.t into v_end
    from (select (d.d0 + make_interval(mins => m.m)) at time zone p_tz as t
            -- a day holds at most two half days: the end falls no earlier than (n - 1) / 2 days after the start's
            from generate_series((v_s::date + greatest(0, (p_n - 1) / 2 - 1))::timestamp, (v_s::date + p_n + 1)::timestamp,
                                 make_interval(days => 1)) g
            cross join lateral (select g as d0) d
            cross join lateral (
              select 1440 as m
              union all select v_bound where coalesce(p_rules->>'granularity', '') <> 'hours'
              -- the hours granularity counts each local day's minutes in half-day lengths: from the start on its own
              -- day, from midnight after it
              union all select (case when d.d0 = v_s::date::timestamp then extract(epoch from (v_s - d.d0)) / 60 else 0 end
                                + j * v_half)::int
                          from generate_series(1, 2) j where p_rules->>'granularity' = 'hours') m
           where m.m between 1 and 1440) c
   where c.t > p_from and public.price_units_in('half_day', p_from, c.t, p_tz, p_rules) >= p_n
   order by c.t
   limit 1;
  return v_end;
end;
$function$

CREATE OR REPLACE FUNCTION public.price_unit_span_end(p_unit text, p_from timestamp with time zone, p_n integer, p_workspace_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select public.price_unit_span_end(p_unit, p_from, p_n, w.timezone, coalesce(w.booking_rules, '{}'::jsonb))
    from public.workspaces w where w.id = p_workspace_id
$function$
