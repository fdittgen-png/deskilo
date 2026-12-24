-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The schedule of a project: its tasks with the working days each takes, what each waits for, and when it was really done.
--   * Only what a person decided is kept: the days of a task, the day it is wished for, its links, its real days. When a
--     task starts and ends, what is critical and when the project ends is calculated by whoever reads the schedule
--     (schedule_board_core), so no stored day ever contradicts the plan.
--   * A task of no days is a milestone. It stands where what it waits for ends; the day it was promised for is kept beside.
--   * No task waits for itself, not in a round either: DKG11 (links, circle).
--   * One door, project_schedule_v1(w, op, data): 'read', 'put' (a task with every link that starts or ends at it) and
--     'remove'. Who issues the invoices of the business has it, never a delegated assistant (command_actor), while the
--     feature is on.
--   * A task that changed since it was read is DK409 (task_changed): nothing is merged. A new task sent twice is one task.

create table public.project_tasks (
 id uuid primary key, workspace_id uuid not null, project uuid not null,
 foreign key(workspace_id,project) references public.freelance_projects(workspace_id,id) on delete cascade,
 title text not null check(length(trim(title)) between 1 and 120),
 phase text not null default '' check(length(phase)<=60),
 days integer not null check(days between 0 and 2000),
 not_before date, promised date, done_from date, done_to date,
 revision integer not null default 1,
 unique(workspace_id,project,id),
 check(promised is null or days=0),
 check((done_from is null)=(done_to is null) and done_to>=done_from)
);
create table public.project_task_links (
 workspace_id uuid not null, project uuid not null, from_task uuid not null, to_task uuid not null,
 kind text not null default 'finish_start' check(kind in ('finish_start','start_start','finish_finish','start_finish')),
 lag integer not null default 0 check(lag between -2000 and 2000),
 primary key(from_task,to_task), check(from_task<>to_task),
 foreign key(workspace_id,project,from_task) references public.project_tasks(workspace_id,project,id) on delete cascade,
 foreign key(workspace_id,project,to_task) references public.project_tasks(workspace_id,project,id) on delete cascade
);
create index project_task_links_by_target on public.project_task_links(to_task);
select public.ensure_system_columns('project_tasks');
select public.ensure_system_columns('project_task_links');
select public.ensure_table_guards('public.project_tasks', array['issueInvoices'], null);
select public.ensure_table_guards('public.project_task_links', array['issueInvoices'], null);
-- no client reads or writes them directly: project_schedule_v1 below is the one way in
revoke all on public.project_tasks,public.project_task_links from public,anon,authenticated;

create function public.project_schedule_v1(w uuid, op text, data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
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
      where l.workspace_id=w and l.project=p.id));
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

 -- the task's links are those sent, whole; one to a task that is gone meanwhile falls away with it
 delete from public.project_task_links where from_task=t.id or to_task=t.id;
 insert into public.project_task_links(workspace_id,project,from_task,to_task,kind,lag)
  select w,p.id,a.id,b.id,coalesce(l->>'kind','finish_start'),coalesce((l->>'lag')::int,0)
   from jsonb_array_elements(coalesce(data->'links','[]'::jsonb)) l
   join public.project_tasks a on a.workspace_id=w and a.project=p.id and a.id=(l->>'from')::uuid
   join public.project_tasks b on b.workspace_id=w and b.project=p.id and b.id=(l->>'to')::uuid
   where t.id in (a.id,b.id);
 if exists(
  with recursive after_it(id) as (
   select to_task from public.project_task_links where from_task=t.id
   union select l.to_task from public.project_task_links l join after_it on l.from_task=after_it.id)
  select from after_it where id=t.id)
 then perform public.refuse('DKG11', '{"field": "links", "reason": "circle"}'::jsonb, 'the tasks would wait for each other'); end if;
 return jsonb_build_object('revision',t.revision);
end
$fn$;
revoke execute on function public.project_schedule_v1(uuid,text,jsonb) from public,anon;
grant execute on function public.project_schedule_v1(uuid,text,jsonb) to authenticated;

-- the workspace export carries the tasks and their links
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('project_tasks', null),
('project_task_links', null);
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1347);
