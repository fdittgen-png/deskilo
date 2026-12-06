-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_session_window(p_args jsonb)
 RETURNS tstzrange
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_from timestamptz := public.mcp_time_arg(p_args, 'from');
  v_to timestamptz := public.mcp_time_arg(p_args, 'to');
begin
  if v_to <= v_from
     or v_to - v_from > make_interval(days => (public.setting_value(null, 'mcp.read_range_days') #>> '{}')::int) then
    return null;
  end if;
  return tstzrange(v_from, v_to);
end;
$function$
