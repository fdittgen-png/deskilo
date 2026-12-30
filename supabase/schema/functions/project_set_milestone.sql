-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_set_milestone(w uuid, data jsonb, buys boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 e public.project_entries;
 named public.project_milestones;
 stands text;
 bills boolean;
begin
 perform public.project_milestones_on(w);
 if not data ? 'milestone' then perform public.refuse('DKG11', '{"field": "milestone", "reason": "missing"}'::jsonb, 'a milestone, or none, is required'); end if;
 select * into p from public.freelance_projects x where x.workspace_id=w and x.id=(data->>'project')::uuid for update;
 if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
 select * into e from public.project_entries x where x.workspace_id=w and x.project=p.id and x.id=(data->>'id')::uuid for update;
 if e.id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "unknown"}'::jsonb, 'unknown entry'); end if;
 if e.supplier is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
 perform public.project_milestone_line_kept(e);
 if e.milestone is not distinct from (data->>'milestone')::uuid then
  -- where it is already, only a word about the extra changes something: without one, what somebody chose by hand stays
  select * into named from public.project_milestones x where x.id=e.milestone;
  bills:=case when data->>'extra' is null or named.amount is null then e.billable else public.project_milestone_bills(named,e.kind,(data->>'extra')::boolean) end;
  if bills=e.billable then return '{"replayed": true}'; end if;
 else
  -- an hour a price included is billable again when it leaves; one somebody marked by hand elsewhere stays as it is
  bills:=e.billable or (e.kind='Time' and exists(select from public.project_milestones x where x.id=e.milestone and x.amount is not null));
  if data->>'milestone' is not null then named:=public.project_milestone_named(w,p.id,(data->>'milestone')::uuid); end if;
  if e.kind='Time' and named.amount is not null then bills:=public.project_milestone_bills(named,e.kind,(data->>'extra')::boolean); end if;
 end if;
 -- time without a price is billable nowhere: asked for on top of a milestone's price it says what is missing, else it stays as it is
 if bills and e.kind='Time' and e.sell is null then
  if named.amount is not null then perform public.refuse('DKG11', '{"field": "sell", "reason": "missing"}'::jsonb, 'time on top of the price needs one of its own'); end if;
  bills:=false;
 end if;
 select s.state into stands from public.project_entry_state(w,p.id) s where s.entry=e.id;
 if stands not in ('ready','not_billable') then
  perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',stands), 'the work is not open to change');
 end if;
 update public.project_entries set milestone=named.id,billable=bills where id=e.id;
 return '{}';
end $function$
