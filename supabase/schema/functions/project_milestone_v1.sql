-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 key_id uuid := (data->>'id')::uuid;
 seen int := (data->>'expected_revision')::int;
 content text := md5(data::text);
 -- a new milestone is asked for once under its id; every later change names a revision, so the same content is the same request
 asked uuid := md5('milestone_'||op||':'||key_id||case when op='save' and seen is null then '' else ':'||content end)::uuid;
 p public.freelance_projects;
 m public.project_milestones; -- as it stands
 n public.project_milestones; -- as this change leaves it
 stands text; -- how far its line is, where it has one
 on_day date := coalesce((data->>'day')::date,public.workspace_today(w));
 held int; -- the open hours a price set just now includes
begin
 perform public.command_actor(w,'issueInvoices');
 perform public.project_milestones_on(w);
 if (op in ('save','achieve','accept','reopen','archive','restore','remove')) is not true then
  perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid milestone action');
 end if;
 if key_id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required'); end if;
 -- the project first and its rows after it, as project_work_v1 takes them; so the milestone is read again once nobody else changes it
 select * into p from public.freelance_projects x where x.workspace_id=w and x.id=coalesce((select y.project from public.project_milestones y
  where y.workspace_id=w and y.id=key_id),(data->>'project')::uuid) for update;
 select * into m from public.project_milestones x where x.workspace_id=w and x.id=key_id for update;
 if public.command_request_begin(w,asked,'project_milestone',content) is not null then return '{"replayed": true}'; end if;
 if op='remove' and m.id is null then return public.command_request_end(w,asked,'{"replayed": true}'); end if; -- somebody already took it out
 if p.id is null and op='save' and seen is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
 if (m.id is null and (op<>'save' or seen is not null)) or m.project<>(data->>'project')::uuid then
  perform public.refuse('DKG11', '{"field": "id", "reason": "unknown"}'::jsonb, 'unknown milestone');
 end if;
 if p.closed_on is not null and op not in ('archive','restore') then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
 if m.archived_on is not null and op in ('save','achieve','accept','reopen') then
  perform public.refuse('DKG11', '{"field": "id", "reason": "archived"}'::jsonb, 'the milestone is archived');
 end if;
 -- first what stands already: whoever wanted it finds it done, and the first day stays
 if (case op when 'achieve' then m.achieved_on is not null when 'accept' then m.accepted_on is not null when 'reopen' then m.achieved_on is null
   when 'archive' then m.archived_on is not null when 'restore' then m.archived_on is null else false end) then
  return public.command_request_end(w,asked,'{"replayed": true}');
 end if;
 if m.id is not null and seen is null then
  if op='save' then perform public.refuse('DKG30', null, 'this id already holds another milestone'); end if;
  perform public.refuse('DKG11', '{"field": "expected_revision", "reason": "missing"}'::jsonb, 'a change names the revision it was read in');
 end if;
 if seen<>m.revision then raise exception 'the milestone changed' using errcode='DK409', detail='{"reason": "milestone_changed"}'; end if;
 select s.state into stands from public.project_entry_state(w,p.id) s where s.entry=public.project_milestone_line_id(m.id);

 n:=m;
 if op='save' then
  if m.id is null then
   n.id:=key_id; n.workspace_id:=w; n.project:=p.id; n.needs_acceptance:=false; n.revision:=0;
   data:='{"title": null, "weight": null}'::jsonb||data;
  end if;
  perform public.project_milestone_check(w,data);
  -- a fact that was not sent stays as it is
  if data ? 'title' then n.title:=btrim(data->>'title'); end if;
  if data ? 'weight' then n.weight:=(data->>'weight')::numeric; end if;
  if data ? 'due' then n.due:=(data->>'due')::date; end if;
  if data ? 'amount' then n.amount:=(data->>'amount')::numeric; end if;
  if data->>'needs_acceptance' is not null then n.needs_acceptance:=(data->>'needs_acceptance')::boolean; end if;
  if stands in ('in_review','invoiced') and (n.amount is distinct from m.amount or n.needs_acceptance<>m.needs_acceptance) then
   perform public.refuse('DKG11', jsonb_build_object('field','amount','reason','line_'||stands), 'the price is on an invoice or its draft');
  end if;
  -- asked only of a day that is new: a title may still change after the dates of the project moved
  if n.due is distinct from m.due and (n.due<p.starts or n.due>p.ends) then
   perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
 elsif op in ('achieve','accept') then
  if op='accept' and not m.needs_acceptance then perform public.refuse('DKG11', '{"field": "id", "reason": "no_acceptance_needed"}'::jsonb, 'nobody has to accept it'); end if;
  if op='accept' and m.achieved_on is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_achieved"}'::jsonb, 'it is not achieved yet'); end if;
  if on_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if on_day<m.achieved_on then perform public.refuse('DKG11', '{"field": "day", "reason": "before_achieved"}'::jsonb, 'it was achieved later'); end if;
  if m.amount is not null and (on_day<p.starts or on_day>p.ends) then perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates'); end if;
  if op='achieve' then n.achieved_on:=on_day;
  else
   perform public.project_milestone_check(w,jsonb_build_object('accepted_by',data->'accepted_by','accepted_reference',data->'accepted_reference'));
   n.accepted_on:=on_day; n.accepted_by:=nullif(btrim(data->>'accepted_by'),''); n.accepted_reference:=nullif(btrim(data->>'accepted_reference'),'');
  end if;
 elsif op='reopen' then
  if stands in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',stands), 'its line is on an invoice or its draft'); end if;
  n.achieved_on:=null; n.accepted_on:=null; n.accepted_by:=null; n.accepted_reference:=null;
 elsif op='archive' then n.archived_on:=public.workspace_today(w);
 elsif op='restore' then n.archived_on:=null;
 else
  if exists(select from public.project_entries x where x.milestone=m.id) or exists(select from public.project_milestone_changes c where c.milestone=m.id and c.what='achieve') then
   perform public.refuse('DKG11', '{"field": "id", "reason": "in_use", "way": "archive"}'::jsonb, 'it was used: archive it');
  end if;
  delete from public.project_milestones where id=m.id;
  return public.command_request_end(w,asked,'{}');
 end if;
 if n is not distinct from m then return public.command_request_end(w,asked,'{"replayed": true}'); end if;

 n.revision:=n.revision+1;
 if m.id is null then
  insert into public.project_milestones(id,workspace_id,project,title,due,weight,amount,needs_acceptance,revision)
   values(n.id,w,n.project,n.title,n.due,n.weight,n.amount,n.needs_acceptance,n.revision) on conflict do nothing;
  if not found then perform public.refuse('DKG30', null, 'this id already holds another milestone'); end if;
 else
  update public.project_milestones set title=n.title,due=n.due,weight=n.weight,amount=n.amount,needs_acceptance=n.needs_acceptance,achieved_on=n.achieved_on,
   accepted_on=n.accepted_on,accepted_by=n.accepted_by,accepted_reference=n.accepted_reference,archived_on=n.archived_on,revision=n.revision where id=m.id;
 end if;
 insert into public.project_milestone_changes(workspace_id,milestone,revision,what,changes)
  select w,n.id,n.revision,op,coalesce(jsonb_object_agg(a.key,jsonb_build_object('from',nullif(b.value,'null'),'to',nullif(a.value,'null'))),'{}')
   from jsonb_each(to_jsonb(n)) a left join jsonb_each(to_jsonb(m)) b on b.key=a.key
   where a.key<>all(public.system_column_names()) and a.key not in ('id','workspace_id','project','revision') and nullif(a.value,'null') is distinct from nullif(b.value,'null');
 if op in ('save','achieve','accept','reopen') then perform public.project_milestone_line(n,p); end if;
 if op='save' and m.id is not null and m.amount is null and n.amount is not null then
  -- the price holds the open hours that stand under it; what is on a draft or an invoice was sold by the hour
  update public.project_entries x set billable=false where x.milestone=m.id and x.kind='Time'
   and x.id in (select s.entry from public.project_entry_state(w,p.id) s where s.state='ready');
  get diagnostics held = row_count;
 end if;
 return public.command_request_end(w,asked,jsonb_build_object('revision',n.revision)||case when held is null then '{}' else jsonb_build_object('not_billable',held) end);
end
$function$
