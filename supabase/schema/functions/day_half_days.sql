-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.day_half_days(p_day date, p_two_from date, p_rules jsonb, p_first_begin numeric, p_last_begin numeric, p_last_end numeric, p_booked numeric)
 RETURNS integer
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  v_opens int := coalesce((p_rules->>'work_start_minutes')::int, 480);
  v_bound int := coalesce((p_rules->>'half_boundary_minutes')::int, 720);
  v_closes int := coalesce((p_rules->>'work_end_minutes')::int, 1020);
begin
  -- working hours that contradict each other are the usual ones, as where a booking is checked
  if not (v_opens >= 0 and v_opens < v_bound and v_bound < v_closes and v_closes <= 1440) then
    if p_day >= p_two_from or v_bound <= 0 or v_bound >= 1440 then
      v_bound := 720;
    end if;
    v_opens := 480;
    v_closes := 1020;
  end if;
  if p_first_begin >= v_bound then return 1; end if;
  if p_last_begin >= v_bound then return 2; end if;
  -- everything begins in the morning: from the first day of the rule on, the time booked decides; two places at the
  -- same time are no more time than one, and an hour in the morning and one at noon are no day
  if p_day >= p_two_from and p_last_end > v_bound
     and least(p_booked, p_last_end - p_first_begin) > greatest(v_bound - v_opens, v_closes - v_bound) then
    return 2;
  end if;
  return 1;
end;
$function$
