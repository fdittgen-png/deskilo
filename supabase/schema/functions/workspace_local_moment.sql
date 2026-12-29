-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_local_moment(p_workspace_id uuid, p_local timestamp without time zone, p_which text)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zone text := public.workspace_zone(p_workspace_id);
  v_near timestamptz;
  v_all timestamptz[];
begin
  -- documents write a year with four digits
  if p_local is null or not isfinite(p_local) or extract(year from p_local) not between 1000 and 9999 then
    perform public.refuse('DKT04', '{"reason": "no_date"}', 'choose a date and a time');
  end if;
  v_near := p_local at time zone v_zone;
  select array_agg(x order by x) into v_all
    from generate_series(v_near - make_interval(hours => 3), v_near + make_interval(hours => 3), make_interval(mins => 15)) x where x at time zone v_zone = p_local;
  if v_all is null then
    perform public.refuse('DKT04', '{"reason": "missing"}', 'this time does not exist on that day: the clocks go forward');
  end if;
  if cardinality(v_all) > 1 and coalesce(p_which, '') not in ('first', 'second') then
    perform public.refuse('DKT04', jsonb_build_object('reason', 'twice', 'first', v_all[1], 'second', v_all[2]), 'this time exists twice on that day: say which');
  end if;
  return v_all[case when p_which = 'second' then cardinality(v_all) else 1 end];
end
$function$
