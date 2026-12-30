-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_report_months_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  return coalesce((
    with recursive sold as (
      select (select min(r.finalized_at) from public.counter_receipts r where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')) as at
      union all
      select (select min(r.finalized_at) from public.counter_receipts r where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')
                 and r.finalized_at >= (date_trunc('month', s.at at time zone v_tz) + make_interval(months => 1)) at time zone v_tz)
        from sold s where s.at is not null
    ), days as (
      select (s.at at time zone v_tz)::date as day from sold s where s.at is not null
      union select (coalesce(f.happened_at, f.created_datetime) at time zone v_tz)::date from public.counter_refunds f where f.workspace_id = p_workspace_id
    )
    select jsonb_agg(m.first order by m.first desc)
      from (select distinct date_trunc('month', d.day)::date as first from days d where not public.till_day_undeclared(p_workspace_id, d.day)) m), '[]'::jsonb);
end;
$function$
