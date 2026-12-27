-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_line(m project_milestones, p freelance_projects)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
 line uuid := public.project_milestone_line_id(m.id);
 sold_on date := case when m.amount is not null and (not m.needs_acceptance or m.accepted_on is not null) then coalesce(m.accepted_on,m.achieved_on) end;
begin
 if exists(select from public.project_entry_state(m.workspace_id,m.project) s where s.entry=line and s.state in ('in_review','invoiced')) then return; end if;
 if sold_on is null then delete from public.project_entries x where x.id=line and x.milestone=m.id; return; end if;
 if sold_on<p.starts or sold_on>p.ends then perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates'); end if;
 insert into public.project_entries(id,workspace_id,project,kind,label,day,minutes,sell,milestone)
  values(line,m.workspace_id,m.project,'Sale',m.title,sold_on,1,m.amount,m.id) -- a sale lasts no time, and the column wants a minute
  on conflict(id) do update set label=excluded.label,day=excluded.day,sell=excluded.sell where project_entries.milestone=excluded.milestone;
 if not found then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
end $function$
