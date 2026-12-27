-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_schedule_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 t public.project_tasks;
 task_id uuid := (data->>'id')::uuid;
 seen integer := (data->>'revision')::int;
begin
 perform public.command_actor(w,'issueInvoices','projectSchedule');
 -- one change of a project's schedule at a time: two links added at once could close a circle that neither closes alone
 if op='read' then
  select * into p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid;
 else
  select * into p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 end if;
 if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;

 if op='read' then
  return jsonb_build_object('title',p.title,'starts',p.starts,'ends',p.ends,
   'tasks',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'phase',x.phase,'days',x.days,
      'not_before',x.not_before,'promised',x.promised,'done_from',x.done_from,'done_to',x.done_to,'revision',x.revision)
      order by x.created_datetime,x.id),'[]') from public.project_tasks x where x.workspace_id=w and x.project=p.id),
   'links',(select coalesce(jsonb_agg(jsonb_build_object('from',l.from_task,'to',l.to_task,'kind',l.kind,'lag',l.lag)
      order by l.created_datetime,l.from_task,l.to_task),'[]') from public.project_task_links l
      where l.workspace_id=w and l.project=p.id))
   ||case when public.feature_effective(w,'projectMilestones') then jsonb_build_object('milestones',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',m.id,
      'title',m.title,'due',m.due,'state',public.project_milestone_state(m))) order by m.due nulls last,m.created_datetime,m.id),'[]') from public.project_milestones m
      where m.workspace_id=w and m.project=p.id and m.archived_on is null)) else '{}' end;
 end if;

 if op='remove' then
  delete from public.project_tasks where workspace_id=w and project=p.id and id=task_id and revision=seen;
  if not found and exists(select from public.project_tasks where workspace_id=w and id=task_id) then
   raise exception 'the task changed' using errcode='DK409', detail='{"reason": "task_changed"}';
  end if;
  return '{}';
 end if;
 if op is distinct from 'put' then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid schedule action'); end if;

 if seen is null then
  insert into public.project_tasks(id,workspace_id,project,title,phase,days,not_before,promised,done_from,done_to)
   values(task_id,w,p.id,btrim(data->>'title'),btrim(coalesce(data->>'phase','')),(data->>'days')::int,(data->>'not_before')::date,
    (data->>'promised')::date,(data->>'done_from')::date,(data->>'done_to')::date)
   on conflict(id) do nothing returning * into t;
  -- the same new task sent again: it stands as it was filed
  if t.id is null then
   select * into t from public.project_tasks where workspace_id=w and project=p.id and id=task_id and revision=1;
   if t.id is not null then return jsonb_build_object('revision',t.revision); end if;
  end if;
 else
  update public.project_tasks set title=btrim(data->>'title'),phase=btrim(coalesce(data->>'phase','')),days=(data->>'days')::int,
    not_before=(data->>'not_before')::date,promised=(data->>'promised')::date,
    done_from=(data->>'done_from')::date,done_to=(data->>'done_to')::date,revision=revision+1
   where workspace_id=w and project=p.id and id=task_id and revision=seen returning * into t;
 end if;
 if t.id is null then
  raise exception 'the task changed' using errcode='DK409', detail='{"reason": "task_changed"}';
 end if;

 -- out goes a link the task was read with and is no longer to have; one nobody had read here yet stays as it is
 delete from public.project_task_links k
  using jsonb_array_elements(coalesce(data->'links_before','[]'::jsonb)) b
  where k.workspace_id=w and k.project=p.id and t.id in (k.from_task,k.to_task)
   and k.from_task=(b->>'from')::uuid and k.to_task=(b->>'to')::uuid
   and not exists(select from jsonb_array_elements(coalesce(data->'links','[]'::jsonb)) l
    where (l->>'from')::uuid=k.from_task and (l->>'to')::uuid=k.to_task);
 -- in goes what is new or other than it was read; what stands as it was read is left to the server, also when somebody
 -- took it out meanwhile. A link to a task that is gone falls away with it
 insert into public.project_task_links(workspace_id,project,from_task,to_task,kind,lag)
  select w,p.id,a.id,b.id,coalesce(l->>'kind','finish_start'),coalesce((l->>'lag')::int,0)
   from jsonb_array_elements(coalesce(data->'links','[]'::jsonb)) l
   join public.project_tasks a on a.workspace_id=w and a.project=p.id and a.id=(l->>'from')::uuid
   join public.project_tasks b on b.workspace_id=w and b.project=p.id and b.id=(l->>'to')::uuid
   where t.id in (a.id,b.id)
    and not exists(select from jsonb_array_elements(coalesce(data->'links_before','[]'::jsonb)) k
     where (k->>'from')::uuid=a.id and (k->>'to')::uuid=b.id
      and coalesce(k->>'kind','finish_start')=coalesce(l->>'kind','finish_start')
      and coalesce((k->>'lag')::int,0)=coalesce((l->>'lag')::int,0))
  on conflict(from_task,to_task) do update set kind=excluded.kind,lag=excluded.lag;
 if exists(
  with recursive after_it(id) as (
   select to_task from public.project_task_links where from_task=t.id
   union select l.to_task from public.project_task_links l join after_it on l.from_task=after_it.id)
  select from after_it where id=t.id)
 then perform public.refuse('DKG11', '{"field": "links", "reason": "circle"}'::jsonb, 'the tasks would wait for each other'); end if;
 return jsonb_build_object('revision',t.revision);
end
$function$
