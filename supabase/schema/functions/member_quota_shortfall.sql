-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_quota_shortfall(p_member_id uuid, p_at timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_tz text;
  v_open int[];
  v_pct int;
  v_period text;
  v_month_first date;
  v_period_start timestamptz;
  v_period_end timestamptz;
  v_open_days int;
  v_included int;
  v_ext int;
  v_used int;
  -- #446 working hours
  v_rules jsonb;
  v_gran text;
  v_bound int;
  v_half_minutes numeric;
begin
  select * into v_member from public.members where id = p_member_id;
  -- #5157: the units used, included and extended of the month come from one calculation (member_month_units),
  -- the one the statement reads too
  v_period := to_char(p_at at time zone (select w.timezone from public.workspaces w where w.id = v_member.workspace_id),
                      'YYYY-MM');
  select q.period_start, q.period_end, q.included_units, q.extended_units, q.used_units
    into v_period_start, v_period_end, v_included, v_ext, v_used
    from public.member_month_units(p_member_id, v_period) q;

  return greatest(0, v_used - v_included - v_ext);
end;
$function$
