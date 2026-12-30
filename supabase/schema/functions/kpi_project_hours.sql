-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_project_hours(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_project_scope(p_workspace_id,
    public.kpi_overview_scope(p_workspace_id, 'projects.hours', p_from, p_to), p_from, p_to);
  v_answer jsonb;
begin
  with entry as materialized (
    select x.project, x.worker, x.supplier is not null as external, x.minutes,
           case when s.state <> 'not_billable' then x.minutes else 0 end as billed
      from public.project_entries x
      join public.project_entry_state(p_workspace_id) s on s.entry = x.id
     where x.workspace_id = p_workspace_id and x.kind = 'Time' and x.review is null
       and x.day between (v_scope ->> 'first_day')::date
                     and least((v_scope ->> 'cutoff')::date, public.workspace_today(p_workspace_id))
  )
  select jsonb_build_object(
      'minutes', (select coalesce(sum(minutes), 0) from entry),
      'billable_minutes', (select coalesce(sum(billed), 0) from entry),
      'projects', (select coalesce(jsonb_agg(jsonb_build_object('project_id', g.project, 'title', p.title, 'minutes', g.minutes,
                            'billable_minutes', g.billed) order by g.minutes desc, p.title, g.project), '[]')
                     from (select project, sum(minutes) minutes, sum(billed) billed from entry group by 1) g
                     join public.freelance_projects p on p.id = g.project),
      -- whose work it is, a supplier's without a name: who supplies is the purchases' to tell
      'people', (select coalesce(jsonb_agg(jsonb_build_object('member_id', g.worker, 'external', g.external, 'minutes', g.minutes,
                            'billable_minutes', g.billed) order by g.minutes desc, g.external, g.worker), '[]')
                   from (select case when not external then worker end worker, external, sum(minutes) minutes, sum(billed) billed
                           from entry group by 1, 2) g))
    into v_answer;
  return jsonb_build_object('kpi', 'projects.hours') || (v_scope - array['currency', 'first_day', 'over']) || v_answer
    || jsonb_build_object(
      'quality', case when (v_scope ->> 'over')::boolean then '[]'::jsonb else '["partial"]' end,
      'reasons', case when (v_scope ->> 'over')::boolean then '[]'::jsonb else '["period_not_over"]' end,
      'computed_at', public.business_now(p_workspace_id));
end
$function$
