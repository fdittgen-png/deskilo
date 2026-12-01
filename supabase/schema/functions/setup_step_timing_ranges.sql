-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_step_timing_ranges()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- Below this many sessions a range would describe one space, not the
  -- step; the app widens the catalogue's figure instead.
  c_minimum_sessions constant int := 5;
begin
  if auth.uid() is null then
    raise exception 'sign in to read the setup guide''s times' using errcode = '42501';
  end if;
  perform public.mcp_require_native();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'step', t.step,
             'low_minutes', t.low,
             'high_minutes', greatest(t.high, t.low + 1),
             'samples', t.samples)
           order by t.step)
      from (
        -- The percentiles interpolate in floating point (300 + 0.2 * 300
        -- is 360.00000000000006): rounded to the millisecond before the
        -- minute is cut, so 360 s reads as 6 min, not 7.
        select s.step,
               count(*) as samples,
               greatest(1, floor(round((percentile_cont(0.5) within group (order by s.duration_seconds))::numeric, 3) / 60))::int as low,
               ceil(round((percentile_cont(0.8) within group (order by s.duration_seconds))::numeric, 3) / 60)::int as high
          from public.setup_step_timings s
         group by s.step
        having count(*) >= c_minimum_sessions
      ) t
  ), '[]'::jsonb);
end;
$function$
