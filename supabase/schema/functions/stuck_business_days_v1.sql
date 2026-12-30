-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stuck_business_days_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or not public.is_platform_owner() then
    perform public.refuse('DKN01', null, 'only the platform owner reads which businesses stand still');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('workspace_id', w.id, 'name', w.name, 'day', s.day, 'job', s.job, 'code', s.code, 'reason', s.reason) order by w.name, w.id)
      from (select distinct on (d.workspace_id) d.workspace_id, d.day, d.job, d.code, d.reason
              from public.workspace_clock_days d
              join public.workspace_clocks c on c.workspace_id = d.workspace_id and c.chosen_at is not null
             where d.outcome = 'failed' and d.counts
               and d.day = (c.stands_at at time zone public.workspace_zone(d.workspace_id))::date + 1
             order by d.workspace_id, d.place) s
      join public.workspaces w on w.id = s.workspace_id), '[]'::jsonb);
end
$function$
