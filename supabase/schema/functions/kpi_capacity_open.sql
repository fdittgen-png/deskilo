-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_capacity_open(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, OUT covered tstzmultirange, OUT open_time tstzmultirange)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text; v_since timestamptz;
begin
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  select a.since into v_since from public.analytics_history a where a.workspace_id = p_workspace_id;
  v_since := coalesce(v_since, public.business_now(p_workspace_id));
  covered := case when greatest(p_from, v_since) < p_to
                    then tstzmultirange(tstzrange(greatest(p_from, v_since), p_to, '[)'))
                    else '{}'::tstzmultirange end;
  select coalesce(range_agg(tstzrange(
           (g.d + make_interval(mins => h.work_start_minutes)) at time zone v_tz,
           (g.d + make_interval(mins => h.work_end_minutes)) at time zone v_tz, '[)')
           * h.valid), '{}'::tstzmultirange) * covered
    into open_time
    from generate_series((p_from at time zone v_tz)::date::timestamp,
                         (p_to at time zone v_tz)::date::timestamp,
                         make_interval(days => 1)) g(d)
    join public.opening_hours_history h
      on h.workspace_id = p_workspace_id
     and h.valid && tstzrange(p_from, p_to, '[)')
   where h.work_end_minutes > h.work_start_minutes
     and extract(isodow from g.d)::int = any (h.open_weekdays)
     and not exists (select 1 from public.closure_days c
                      where c.workspace_id = p_workspace_id
                        and c.day = g.d::date);
end;
$function$
