-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_apply_period(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m record;
  v_from integer;
  v_to integer;
  v_day date;
begin
  if not (p_args ? 'period' or p_args ? 'date') then
    return p_args;
  end if;
  if p_args ? 'starts_at' or p_args ? 'ends_at' then
    raise exception using errcode = '22023', message = 'period';
  end if;
  if coalesce(p_args->>'date', '') !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception using errcode = '22023', message = 'date';
  end if;
  v_day := (p_args->>'date')::date;
  select * into m from public.mcp_booking_period_minutes(p_workspace_id);
  case p_args->>'period'
    when 'morning' then v_from := m.work_start; v_to := m.half_boundary;
    when 'afternoon' then v_from := m.half_boundary; v_to := m.work_end;
    when 'full_day' then v_from := m.work_start; v_to := m.work_end;
    else raise exception using errcode = '22023', message = 'period';
  end case;
  return (p_args - 'date' - 'period') || jsonb_build_object(
    'starts_at', to_jsonb(((v_day::timestamp + make_interval(mins => v_from)) at time zone m.tz)) #>> '{}',
    'ends_at', to_jsonb(((v_day::timestamp + make_interval(mins => v_to)) at time zone m.tz)) #>> '{}');
end;
$function$
