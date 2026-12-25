-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.expense_schedule_index(p_anchor date, p_unit text, p_every integer, p_from date)
 RETURNS integer
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_months int := (extract(year from p_from)::int - extract(year from p_anchor)::int) * 12
                  + extract(month from p_from)::int - extract(month from p_anchor)::int;
  v_k int;
begin
  -- a first guess that is never too late; the loop then steps over the one or two dates it may be early
  v_k := greatest(0, case p_unit
    when 'day' then (p_from - p_anchor) / p_every
    when 'week' then (p_from - p_anchor) / (7 * p_every)
    when 'month' then v_months / p_every
    else v_months / (12 * p_every) end);
  while public.expense_schedule_due(p_anchor, p_unit, p_every, v_k) < p_from loop
    v_k := v_k + 1;
  end loop;
  return v_k;
end;
$function$
