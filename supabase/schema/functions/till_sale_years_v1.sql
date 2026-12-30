-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_sale_years_v1(p_workspace_id uuid)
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
      -- from one year to the next one that has a receipt, so that a long history is not read whole
      select (select min(r.finalized_at) from public.counter_receipts r
               where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')) as at
      union all
      select (select min(r.finalized_at) from public.counter_receipts r
               where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')
                 and r.finalized_at >= (date_trunc('year', s.at at time zone v_tz) + make_interval(years => 1)) at time zone v_tz)
        from sold s where s.at is not null
    )
    select jsonb_agg(extract(year from s.at at time zone v_tz)::int order by s.at desc) from sold s where s.at is not null), '[]'::jsonb);
end;
$function$
