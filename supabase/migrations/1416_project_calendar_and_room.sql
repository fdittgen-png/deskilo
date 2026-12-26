-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the events without an hour are told to who asks with "whole_days": an app of the last release does not, and gets the answers it had)
--
-- The planned events without an hour stand on the calendar.
--
--   * 'dated' with "whole_days" answers them too, on each day of the business the two moments touch. Recorded time and sales without an hour stay
--     out: they are done, and nobody looks for them on a day to come.
--   * The limit of 1,000, "next" and "total" hold for both together; an event without an hour has its place at the begin of its day.

-- restates 1415
create or replace function public.project_book_part(w uuid, op text, data jsonb)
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
 zone_name text := (select coalesce(nullif(x.timezone,''),'UTC') from public.workspaces x where x.id=w);
 whole_days boolean := coalesce((data->>'whole_days')::boolean,false);
 first_date date;
 final_date date;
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
  -- the days of the business the two moments touch; one that ends at midnight does not touch the day that begins there
  first_date:=(since at time zone zone_name)::date;
  final_date:=((until-make_interval(secs => 0.000001)) at time zone zone_name)::date;
  select (select count(*) from public.project_entries b where b.workspace_id=w and b.at_time>=since and b.at_time<until and (b.supplier is null or buys))
   +(select count(*) from public.project_entries b where b.workspace_id=w and whole_days and b.kind='Event' and b.at_time is null
      and b.day between first_date and final_date and (b.supplier is null or buys)) into in_all;
  -- an event without an hour has its place at the begin of its day
  page:=array(select d.b from (
     select b,b.at_time as hour from public.project_entries b where b.workspace_id=w and b.at_time>=greatest(since,last_hour) and b.at_time<until
      and (b.supplier is null or buys)
     union all
     select b,b.day::timestamp at time zone zone_name from public.project_entries b where b.workspace_id=w and whole_days and b.kind='Event' and b.at_time is null
      and b.day between first_date and final_date and (b.supplier is null or buys)) d
    where after is null or (d.hour,(d.b).id)>(last_hour,last_id)
   order by d.hour,(d.b).id limit most+1);
 end if;
 if cardinality(page)>most then
  next:=jsonb_build_object('at_time',case when op='dated' then coalesce(page[most].at_time,page[most].day::timestamp at time zone zone_name) else page[most].at_time end,'id',page[most].id)||case when op='entries' then jsonb_build_object('day',page[most].day) else '{}' end;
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
 'One part of the project book, for project_work_v1: the projects, the entries of one project, or the entries of all projects with an hour between two moments, with "whole_days" together with the planned events without an hour on the days these touch. At most 1,000 entries, with their number in all and the place where the next part begins. Costs, suppliers and their entries only to who manages purchases.';

select public.set_deskilo_schema_version(1416);
