-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three new questions at a door that is there; an app of the last release goes on asking for 'list', which answers what it did)
--
-- The project book is read in parts.
--
--   * 'projects' answers the projects, 'entries' the entries of one project, 'dated' the entries of all projects with an hour
--     between two moments. Each has the rights of 'list' and sends only what an app reads.
--   * An answer holds at most 1,000 entries. It says how many there are in all, and where the next part begins.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

create index project_entries_by_hour on public.project_entries (workspace_id, at_time) where at_time is not null;

create function public.project_book_part(w uuid, op text, data jsonb)
 returns jsonb
 language plpgsql
 stable
 set search_path to 'public'
as $function$
declare
 most constant int := 1000;
 longest constant interval := make_interval(days => 400);
 buys boolean := public.has_permission(w,'managePurchases');
 only_project uuid := case when op='entries' then (data->>'project')::uuid end;
 since timestamptz := (data->>'from')::timestamptz;
 until timestamptz := (data->>'to')::timestamptz;
 after jsonb := nullif(data->'after','null');
 last_day date;
 last_hour timestamptz;
 last_id uuid;
 page public.project_entries[];
 in_all int;
 states jsonb := '{}';
 next jsonb;
 answer jsonb;
begin
 if op='projects' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'title',a.title,'category',a.category,'category_id',a.category_id,
     'customer',a.customer,'starts',a.starts,'ends',a.ends,'hours',a.hours,'budget',a.budget,'lead',a.lead,'supply',a.supply,'vat_rate_id',a.vat_rate_id,
     'revision',a.revision,'closed_on',a.closed_on)||case when buys then jsonb_build_object('cost_budget',a.cost_budget) else '{}' end order by a.starts desc,a.id),'[]')
    from public.freelance_projects a where a.workspace_id=w));
 end if;
 if after is not null then
  -- the place where the part before it ended: a place in the order and no right to read anything
  if jsonb_typeof(after)<>'object' or after->>'id' is null or (op='entries' and after->>'day' is null) or (op='dated' and after->>'at_time' is null) then
   perform public.refuse('DKG11', '{"field": "after", "reason": "invalid"}'::jsonb, 'the place to read on from is not one');
  end if;
  last_day:=(after->>'day')::date; last_hour:=coalesce((after->>'at_time')::timestamptz,'infinity'); last_id:=(after->>'id')::uuid;
 end if;
 if op='entries' then
  if not exists(select from public.freelance_projects a where a.workspace_id=w and a.id=only_project) then
   perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project');
  end if;
  select count(*) into in_all from public.project_entries b where b.workspace_id=w and b.project=only_project and (b.supplier is null or buys);
  -- an entry without an hour stands after those of its day that have one
  page:=array(select b from public.project_entries b where b.workspace_id=w and b.project=only_project and (b.supplier is null or buys)
    and (after is null or b.day<last_day or (b.day=last_day and (coalesce(b.at_time,'infinity'),b.id)>(last_hour,last_id)))
   order by b.day desc,coalesce(b.at_time,'infinity'),b.id limit most+1);
 else
  if since is null then perform public.refuse('DKG11', '{"field": "from", "reason": "missing"}'::jsonb, 'a begin is required'); end if;
  if until is null then perform public.refuse('DKG11', '{"field": "to", "reason": "missing"}'::jsonb, 'an end is required'); end if;
  if until<=since then perform public.refuse('DKG11', '{"field": "to", "reason": "before_start"}'::jsonb, 'the end lies before the begin'); end if;
  if until>since+longest then perform public.refuse('DKG11', '{"field": "to", "reason": "too_long"}'::jsonb, 'at most 400 days are read at once'); end if;
  select count(*) into in_all from public.project_entries b where b.workspace_id=w and b.at_time>=since and b.at_time<until and (b.supplier is null or buys);
  page:=array(select b from public.project_entries b where b.workspace_id=w and b.at_time>=greatest(since,last_hour) and b.at_time<until
    and (b.supplier is null or buys) and (after is null or (b.at_time,b.id)>(last_hour,last_id))
   order by b.at_time,b.id limit most+1);
 end if;
 if cardinality(page)>most then
  next:=jsonb_build_object('at_time',page[most].at_time,'id',page[most].id)||case when op='entries' then jsonb_build_object('day',page[most].day) else '{}' end;
  page:=page[1:most];
 end if;
 -- looked up by its key, not joined: a planner without figures would go through all states for each entry
 if exists(select from unnest(page) b where b.kind in ('Time','Sale')) then
  select coalesce(jsonb_object_agg(s.entry,s.state),'{}') into states from public.project_entry_state(w,only_project) s;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'project',b.project,'kind',b.kind,'label',b.label,'day',b.day,'minutes',b.minutes,'at_time',b.at_time,
    'sell',b.sell,'created_by_user',b.created_by_user,'worker',b.worker,'done_on',b.done_on,'quantity',b.quantity,'unit',b.unit,'item',b.item,'variant',b.variant,
    -- an entry whose line was taken out of its draft names no draft
    'invoice',case when s.state is null or s.state not in ('ready','not_billable') then b.invoice end)
   ||case when s.state is null then '{}' else jsonb_build_object('state',s.state) end
   ||case when buys then jsonb_build_object('supplier',b.supplier,'cost',b.cost,'cost_net',b.cost_net,'bill',b.bill) else '{}' end order by b.ordinality),'[]')
  into answer from unnest(page) with ordinality b cross join lateral (select states->>b.id::text state) s;
 return jsonb_build_object('entries',answer,'next',next,'total',in_all)
  -- what each supplier asked last for an hour, on whatever project: a new time of theirs begins with it
  ||case when buys and op='entries' and after is null then jsonb_build_object('last_costs',(select coalesce(jsonb_object_agg(l.supplier,l.cost_net),'{}')
    from (select distinct on (b.supplier) b.supplier,b.cost_net from public.project_entries b
     where b.workspace_id=w and b.kind='Time' and b.supplier is not null and b.cost_net is not null and b.review is null
     order by b.supplier,b.day desc,coalesce(b.at_time,'infinity'),b.id) l)) else '{}' end;
end $function$;
revoke execute on function public.project_book_part(uuid, text, jsonb) from public, anon, authenticated;
comment on function public.project_book_part(uuid, text, jsonb) is
 'One part of the project book, for project_work_v1: the projects, the entries of one project, or the entries of all projects with an hour between two moments. At most 1,000 entries, with their number in all and the place where the next part begins. Costs, suppliers and their entries only to who manages purchases.';

-- ── the door asks for them with the rights of the list ──
do $do$
declare
  v_def text := pg_get_functiondef('public.project_work_v1(uuid, text, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, 'if op not in (''list'',''draft'',''overview'') then', 'if op not in (''list'',''projects'',''entries'',''dated'',''draft'',''overview'') then');
  v_def := pg_temp.anchor_replace(v_def, ' elsif op=''overview'' then',
    ' elsif op in (''projects'',''entries'',''dated'') then' || chr(10) || '  return public.project_book_part(w,op,data);' || chr(10) || ' elsif op=''overview'' then');
  if v_def is null then raise exception '1415: the project_work_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end $do$;

select public.set_deskilo_schema_version(1415);
