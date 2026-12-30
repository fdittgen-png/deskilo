-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more key in what a request may say, "billable" of a new time and "sell" of one that becomes billable, and one in an answer, "rated" of a
--  member's project. An app of the last release sends neither and goes on as before; a member without a rate there is no longer refused)
-- audience: all row readers (no app role reads project_entries itself, project_work_v1 answers for it)
--
-- Hours a business works for itself need no price.
--
--   * Time that is not billable may stand without a price. Time that is billable, and every sale, needs one: the table says it, for every path.
--   * Written down on a project with "billable": false, time takes no price; its cost stays. A sale is taken off the bill on its card, as before.
--   * A member without a rate on the team records such time instead of being refused, and reads of each project whether they have a rate there.
--     A rate set later changes no entry that stands.
--   * Made billable, time without a price needs one in the same request. The price an entry has is not changed that way.
--   * A milestone makes no time billable that has no price: under one, away from it or on top of its price.
--   * What reads the work goes on as it was: such time has the state 'not_billable', which no invoice, sum of sales or closing counts.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- weaker than the rule before it, so every row that stands keeps to it
alter table public.project_entries
  drop constraint project_entries_check1,
  add constraint project_entries_billed_price check (sell is not null or kind not in ('Time', 'Sale') or (kind = 'Time' and not billable));

do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.project_fields_check(uuid,text,jsonb)'::regprocedure),
    $a$  when entry and data->>'kind' in ('Time','Sale') and data->>'sell' is null then '{"field": "sell", "reason": "missing"}'$a$,
    $n$  when entry and (data->>'billable')::boolean is false and data->>'kind'<>'Time' then '{"field": "billable", "reason": "unexpected"}'
  when entry and (data->>'billable')::boolean is false and data->>'sell' is not null then '{"field": "sell", "reason": "unexpected"}'
  when entry and (data->>'billable')::boolean is false and (data->>'extra')::boolean then '{"field": "extra", "reason": "unexpected"}'
  when entry and data->>'kind' in ('Time','Sale') and data->>'sell' is null and (data->>'billable')::boolean is not false then '{"field": "sell", "reason": "missing"}'$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.project_set_milestone(uuid,jsonb,boolean)'::regprocedure),
    $a$ select s.state into stands from public.project_entry_state(w,p.id) s where s.entry=e.id;$a$,
    $n$ -- time without a price is billable nowhere: asked for on top of a milestone's price it says what is missing, else it stays as it is
 if bills and e.kind='Time' and e.sell is null then
  if named.amount is not null then perform public.refuse('DKG11', '{"field": "sell", "reason": "missing"}'::jsonb, 'time on top of the price needs one of its own'); end if;
  bills:=false;
 end if;
 select s.state into stands from public.project_entry_state(w,p.id) s where s.entry=e.id;$n$);
end
$patch$;

-- restates 1445: 8 of 228 lines change
CREATE OR REPLACE FUNCTION public.project_work_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects; n public.freelance_projects;
 seen int := (data->>'expected_revision')::int;
 buys boolean := public.has_permission(w,'managePurchases'); -- asked once, also for a book of thousands of entries
 e public.project_entries; me public.members;
 mark public.project_milestones; -- the milestone the work is for
 sid uuid := (data->>'supplier')::uuid;
 wid uuid := (data->>'worker')::uuid;
 employed boolean := exists(select from public.members m where m.workspace_id=w and m.id=wid and m.status='active' and not m.is_kiosk);
 key_id uuid := (data->>'id')::uuid;
 zone_name text; last_day date;
 booked jsonb := '{}'; -- the day, the hour and the length a reserved place gives its event
 state text; -- how far a time or a sale is; other kinds have none
 -- what was sent, and the request it is: an app that lost the answer sends both again. The id of the row alone would not do:
 -- a converted event keeps the id its own 'add' was asked with. A convert names its content too, so somebody who converts
 -- the same event with other values is told that it changed, not that the request is another one.
 content text := md5(data::text);
 asked uuid := case op when 'convert' then md5(op||':'||key_id||':'||content)::uuid else md5(op||':'||key_id)::uuid end;
begin
 -- a member's own time has rules of its own; whoever may invoice goes on below, also when they are on the team, unless they record time
 -- without a word of its price, as the page of a member does: that is their own time like everybody's
 if op in ('mine','submit','withdraw') or (op in ('add','remove') and not public.has_permission(w,'issueInvoices'))
  or (op='add' and data->>'kind'='Time' and not data ?| array['sell','billable','worker','supplier','milestone']
   and public.has_permission(w,'recordProjectTime') and public.feature_effective(w,'projectTime')) then
  return public.project_member_time(w,op,data);
 end if;
 me:=public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op not in ('list','projects','entries','dated','draft','overview','milestones') then perform public.command_actor(w,'issueInvoices','standaloneInvoicing'); end if;
 if op in ('create','update') and data ? 'cost_budget' and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('create','add','convert','remove') and key_id is null then
  perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required');
 end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(case when buys then to_jsonb(a)
      else to_jsonb(a)-'cost_budget' end order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   -- an entry whose line was taken out of its draft names no draft: an app that knows no state offers it again too
   'entries',(select coalesce(jsonb_agg((case when buys then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end)-'invoice_line'-'review'-'event'-'reservation'-'milestone'||case when b.reservation is null then '{}' else public.project_entry_booking(w,b.reservation,b.at_time,b.minutes) end||case when s.state is null then '{}'
       when s.state in ('ready','not_billable') then jsonb_build_object('state',s.state,'invoice',null) else jsonb_build_object('state',s.state) end order by day desc,at_time),'[]')
     from public.project_entries b left join public.project_entry_state(w) s on s.entry=b.id where workspace_id=w and (b.supplier is null or buys)
      -- an app that does not ask for them would add these hours up as posted ones
      and (b.review is null or (data->>'states')::boolean)));
 elsif op in ('projects','entries','dated') then
  return public.project_book_part(w,op,data);
 elsif op='overview' then
  return public.project_overview(w,(data->>'project')::uuid);
 elsif op='milestones' then
  return public.project_milestone_list(w,(data->>'project')::uuid);
 elsif op='set_milestone' then
  return public.project_set_milestone(w,data,buys);
 elsif op='documents' then -- not for an assistant, who reads none of these documents elsewhere: command_actor refused them above
  return public.project_documents(w,(data->>'project')::uuid);
 elsif op='create' then
  if public.command_request_begin(w,asked,'project_create',content) is not null then return '{"replayed": true}'; end if;
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id,lead,supply,vat_rate_id,cost_budget,place_country,place_vat_reviewed) values(key_id,w,(data->>'customer')::uuid,data->>'title',nullif(btrim(data->>'category'),''),
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid,
   (data->>'lead')::uuid,data->>'supply',(data->>'vat_rate_id')::uuid,(data->>'cost_budget')::numeric,
   nullif(public.eu_country_code(data->>'place_country'),''),(data->>'place_vat_reviewed')::boolean)
   on conflict do nothing;
  if not found then perform public.refuse('DKG30', null, 'this id already holds another project'); end if;
  return public.command_request_end(w,asked,'{}');
 elsif op='update' then
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  select * into p from public.freelance_projects where workspace_id=w and id=key_id for update;
  if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
  -- the project as this save leaves it: what every app sends, and of the newer facts only those that were sent
  n:=p;
  n.customer:=(data->>'customer')::uuid; n.title:=data->>'title'; n.category:=nullif(btrim(data->>'category'),'');
  n.category_id:=nullif(data->>'category_id','')::uuid; n.starts:=(data->>'starts')::date; n.ends:=(data->>'ends')::date;
  n.hours:=(data->>'hours')::numeric; n.budget:=(data->>'budget')::numeric;
  if data ? 'lead' then n.lead:=(data->>'lead')::uuid; end if;
  if data ? 'supply' then n.supply:=data->>'supply'; end if;
  if data ? 'vat_rate_id' then n.vat_rate_id:=(data->>'vat_rate_id')::uuid; end if;
  if data ? 'cost_budget' then n.cost_budget:=(data->>'cost_budget')::numeric; end if;
  if data ? 'place_country' then n.place_country:=nullif(public.eu_country_code(data->>'place_country'),''); end if;
  -- what was said of the VAT there was said of that country, that customer and that kind of service: another one is judged anew
  if data ? 'place_vat_reviewed' then n.place_vat_reviewed:=(data->>'place_vat_reviewed')::boolean;
  elsif (n.place_country,n.customer,n.supply) is distinct from (p.place_country,p.customer,p.supply) then n.place_vat_reviewed:=null; end if;
  if seen<>p.revision then
   -- a category is kept under its name in the list: one that was typed stands there with its id, one that was picked with its label
   if n.category_id=p.category_id or (n.category_id is null and lower(n.category)=lower(btrim(p.category))) then
    n.category_id:=p.category_id; n.category:=p.category;
   end if;
   if p.revision=seen+1 and n is not distinct from p then return jsonb_build_object('replayed',true,'revision',p.revision); end if;
   raise exception 'the project changed' using errcode = 'DK409', detail = '{"reason": "project_changed"}';
  end if;
  update public.freelance_projects set customer=n.customer,title=n.title,category=n.category,category_id=n.category_id,starts=n.starts,ends=n.ends,
   hours=n.hours,budget=n.budget,lead=n.lead,supply=n.supply,vat_rate_id=n.vat_rate_id,cost_budget=n.cost_budget,
   place_country=n.place_country,place_vat_reviewed=n.place_vat_reviewed,revision=revision+1
   where id=p.id returning * into p;
  perform public.refuse('DKG11', jsonb_build_object('field','day','reason','outside_project','entries',o.n),
   'entries lie outside the project dates')
   from (select count(*) n from public.project_entries x where x.workspace_id=w and x.project=p.id
    and (x.day<p.starts or x.day>p.ends)) o where o.n>0;
  return case when seen is null then '{}' else jsonb_build_object('revision',p.revision) end;
 end if;
 select * into strict p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 -- a request that was answered before the project was closed gets its answer again
 if p.closed_on is not null and (op in ('add','convert','rate','invoice','bill') or op='set_billable' and (data->>'billable')::boolean)
   and not exists(select from public.command_request r where r.workspace_id=w and r.request_id=coalesce(asked,(data->>'request_id')::uuid)) then
  perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed');
 end if;
 if op in ('close_project','reopen_project') then
  if (p.closed_on is null)=(op='reopen_project') then return '{"replayed": true}'; end if; -- the first day stays
  if op='close_project' then
   last_day:=coalesce((data->>'day')::date,public.workspace_today(w));
   if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
   perform public.refuse('DKG11', jsonb_build_object('field','project','reason','open_work','ready',o.ready,'in_review',o.in_review,'awaiting',o.awaiting)
     -- a price nobody accepted yet has no line that would keep the project open; said only where there is one
     ||case when o.milestones>0 then jsonb_build_object('milestones',o.milestones) else '{}' end, 'work is still to be invoiced')
    from (select count(*) filter (where s.state='ready') ready,count(*) filter (where s.state='in_review') in_review,
      count(*) filter (where s.state='awaiting') awaiting,(select count(*) from public.project_milestones m where m.workspace_id=w and m.project=p.id
       and m.amount is not null and public.project_milestone_state(m)='awaiting' and public.feature_effective(w,'projectMilestones')) milestones
      from public.project_entry_state(w,p.id) s) o
    where o.ready+o.in_review+o.awaiting+o.milestones>0;
  end if;
  update public.freelance_projects set closed_on=last_day where id=p.id; -- not a new revision: it is no change of what the form shows
  return '{}';
 end if;
 if op='invoice' then
  return public.project_invoice_entries(w,op,data,p,buys);
 end if;
 if op in ('add','convert') then
  if sid is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if public.command_request_begin(w,asked,'project_'||op,content) is not null then return '{"replayed": true}'; end if;
  if op='convert' then
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time' returning * into e;
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if op='add' and data->>'reservation' is not null then
   booked:=public.project_booking_times(w,data);
   -- the booking stands on the project already: no second event is made of it
   if exists(select from public.project_entries x where x.project=p.id and x.reservation=(booked->>'reservation')::uuid) then return public.command_request_end(w,asked,'{"replayed": true}'); end if;
  elsif e.reservation is not null then booked:=jsonb_build_object('reservation',e.reservation,'day',e.day,'at_time',e.at_time,'minutes',e.minutes,'member',e.worker); end if;
  if data->>'milestone' is not null then mark:=public.project_milestone_named(w,p.id,(data->>'milestone')::uuid);
  -- an event keeps its milestone when it becomes time, also where the app knows none
  elsif op='convert' and not data ? 'milestone' then select * into mark from public.project_milestones m where m.workspace_id=w and m.id=e.milestone; end if;
  data:=data||(booked-'member'); -- what was sent beside a booking counts for nothing
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  -- a worker who left may stay on the time their event becomes
  if wid is not null and wid is distinct from e.worker and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
  if data->>'kind' in ('Time','Event') and sid is null and not data ? 'worker' then wid:=coalesce(e.worker,(booked->>'member')::uuid,case when not me.is_kiosk then me.id end); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,worker,day,at_time,minutes,sell,cost,cost_net,quantity,unit,item,variant,reservation,milestone,billable,place)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric,(data->>'quantity')::numeric,
    -- the unit the price was said for stays, also when the item gets another one
    coalesce(nullif(btrim(data->>'unit'),''),(select i.inventory_unit from public.services i where i.workspace_id=w and i.id=(data->>'item')::uuid)),
    (data->>'item')::uuid,(data->>'variant')::uuid,(booked->>'reservation')::uuid,mark.id,
    (data->>'billable')::boolean is not false and public.project_milestone_bills(mark,data->>'kind',(data->>'extra')::boolean),nullif(btrim(data->>'place'),''))
   on conflict do nothing returning * into e;
  if e.id is null then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  select timezone into strict zone_name from public.workspaces where id=w;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  return public.command_request_end(w,asked,'{}');
 end if;
 if op='remove' and not exists(select from public.project_entries where workspace_id=w and project=p.id and id=key_id) then
  return '{"replayed": true}'; -- somebody already took it out
 end if;
 select * into strict e from public.project_entries where workspace_id=w and project=p.id and id=key_id for update;
 if e.supplier is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('assign','done','reopen') then
  if e.kind<>'Event' then perform public.refuse('DKG11', '{"field": "id", "reason": "not_an_event"}'::jsonb, 'not an event'); end if;
  if op='assign' then
   if not data ? 'worker' then perform public.refuse('DKG11', '{"field": "worker", "reason": "missing"}'::jsonb, 'a worker, or nobody, is required'); end if;
   -- first what stands already: a request sent again finds its own answer, also after the event was done or the member left
   if wid is not distinct from e.worker then return '{"replayed": true}'; end if;
   if e.done_on is not null then perform public.refuse('DKG11', '{"field": "id", "reason": "done"}'::jsonb, 'the event is done'); end if;
   if data ? 'expected_worker' and (data->>'expected_worker')::uuid is distinct from e.worker then
    raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}';
   end if;
   if wid is not null and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
   update public.project_entries set worker=wid where id=e.id; return '{}';
  end if;
  last_day:=case when op='done' then coalesce((data->>'day')::date,public.workspace_today(w)) end;
  if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if (e.done_on is null)=(last_day is null) then return '{"replayed": true}'; end if; -- the first day stays
  update public.project_entries set done_on=last_day where id=e.id; return '{}';
 end if;
 if op='rate' then
  -- what an hour of this member is invoiced at from now on: what they recorded before keeps the price it was recorded with
  if e.kind<>'Partner' or e.worker is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_a_member"}'::jsonb, 'not a member of the team'); end if;
  if not data ? 'sell' then perform public.refuse('DKG11', '{"field": "sell", "reason": "missing"}'::jsonb, 'a rate, or none, is required'); end if;
  perform public.project_fields_check(w,'add',jsonb_build_object('kind','Partner','label','rate','day',e.day,'minutes',1,'worker',e.worker,'sell',data->'sell'));
  if e.sell is not distinct from (data->>'sell')::numeric then return '{"replayed": true}'; end if;
  update public.project_entries set sell=(data->>'sell')::numeric where id=e.id;
  return '{}';
 end if;
 if op in ('remove','set_billable','bill') then state:=(select s.state from public.project_entry_state(w,p.id) s where s.entry=e.id); end if;
 -- time that nobody accepted is not work of the project yet; the member's returned time may only be taken out
 if state='awaiting' or (state='returned' and op<>'remove') then
  perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the time was not accepted');
 end if;
 if op='set_billable' then
  if state is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_billable_kind"}'::jsonb, 'only time and sales are invoiced'); end if;
  if data->>'billable' is null then perform public.refuse('DKG11', '{"field": "billable", "reason": "missing"}'::jsonb, 'billable or not is required'); end if;
  -- a price is given once, with the word that makes time billable; the price an entry has is changed by nobody here
  if data->>'sell' is not null and (not (data->>'billable')::boolean or e.sell is not null and (not e.billable or e.sell<>(data->>'sell')::numeric)) then
   perform public.refuse('DKG11', '{"field": "sell", "reason": "unexpected"}'::jsonb, 'no price is expected here');
  end if;
  if e.billable=(data->>'billable')::boolean then return '{"replayed": true}'; end if;
  if state in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the work is on an invoice or its draft'); end if;
  if e.sell is null then perform public.project_fields_check(w,'add',jsonb_build_object('kind',e.kind,'label',e.label,'day',e.day,'minutes',e.minutes,'sell',data->'sell')); end if;
  update public.project_entries set billable=not e.billable,sell=coalesce(e.sell,(data->>'sell')::numeric) where id=e.id; return '{}';
 end if;
 if op='remove' then perform public.project_milestone_line_kept(e); end if;
 if op='remove' and e.bill is null and coalesce(state,'ready') in ('ready','not_billable','returned') then
  delete from public.project_entries where id=e.id; return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  return public.project_draft_answer(w,e.invoice);
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 return public.project_invoice_entries(w,op,data,p,buys);
end $function$;
revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;

-- restates 1445: 7 of 144 lines change
CREATE OR REPLACE FUNCTION public.project_member_time(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  me public.members; p public.freelance_projects;
  was public.project_entries; e public.project_entries;
  key_id uuid := (data->>'id')::uuid;
  asked uuid := md5('add:'||key_id)::uuid; -- the request an issuer's add would be
  booked jsonb;
  closed text;
  zone_name text := (select coalesce(nullif(timezone,''),'UTC') from public.workspaces where id=w);
begin
  select * into me from public.members m where m.workspace_id=w and m.user_id=auth.uid() and m.status='active';
  closed:=public.project_own_work_closed(me.id);
  if closed='right' or (op<>'mine' and public.mcp_is_delegated()) then
    perform public.refuse('DKN01', '{"reason": "right"}'::jsonb, 'not allowed to record time');
  end if;
  if closed is not null then
    perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'members'' time is off');
  end if;
  if op='mine' then
    return (with team as materialized (
        select x.* from public.freelance_projects x where x.workspace_id=w
          and exists(select from public.project_entries t where t.workspace_id=w and t.project=x.id and t.kind='Partner' and t.worker=me.id))
      select jsonb_build_object(
        'projects',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'title',t.title,'starts',t.starts,'ends',t.ends,'closed_on',t.closed_on,
            'rated',exists(select from public.project_entries r where r.workspace_id=w and r.project=t.id and r.kind='Partner' and r.worker=me.id and r.sell is not null))
          order by t.starts desc,t.id),'[]') from team t),
        'entries',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'project',x.project,'day',x.day,'at_time',x.at_time,'minutes',x.minutes,
            'label',x.label,'state',coalesce(x.review,'posted'),
            'reason',case when x.review='returned' then (select d.reason from public.event_decisions d where d.event_id=x.event and d.reason is not null limit 1) end)
          order by x.day desc,x.at_time,x.id),'[]')
          from public.project_own_work(me.id) x where x.kind='Time'),
        'events',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'project',x.project,'day',x.day,'at_time',x.at_time,'minutes',x.minutes,
            'label',x.label,'place',x.place,'done_on',x.done_on)||case when x.reservation is null then '{}' else jsonb_build_object('removable',x.created_by_user=me.user_id)||public.project_entry_booking(w,x.reservation,x.at_time,x.minutes) end order by x.day,x.at_time nulls first,x.id),'[]')
          from public.project_own_work(me.id) x where x.kind='Event')));
  end if;
  if key_id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required'); end if;
  select * into was from public.project_entries x
   where x.workspace_id=w and x.project=(data->>'project')::uuid and x.id=key_id and x.kind='Time' and x.worker=me.id;
  if op='remove' and was.id is null then
    -- an event they reserved a place for is theirs to take out again; the booking stays
    delete from public.project_entries x where x.workspace_id=w and x.project=(data->>'project')::uuid and x.id=key_id and x.kind='Event'
      and x.worker=me.id and x.reservation is not null and x.created_by_user=me.user_id;
    if found then return '{}'; end if;
  end if;
  -- what is theirs stays theirs to take back or out after they left the team; everything else asks for the team, and a project that is
  -- not theirs answers as one that does not exist
  if was.id is null or op in ('add','submit') then
    select * into p from public.freelance_projects x where x.workspace_id=w and x.id=(data->>'project')::uuid
      and exists(select from public.project_entries t where t.workspace_id=w and t.project=x.id and t.kind='Partner' and t.worker=me.id) for update;
    if p.id is null then perform public.refuse('DKN01', '{"reason": "team"}'::jsonb, 'not on the team of this project'); end if;
  end if;
  if op='withdraw' and was.review='awaiting' then
    -- without a lock on the entry: a decision takes the request first and the entry after it, and so does this
    if exists(select from public.events x where x.id=was.event and x.status='pending') then
      perform public.withdraw_event_v1(w,md5('withdraw:'||was.event)::uuid,was.event);
    else -- the request is gone, and with it everybody who could decide it
      update public.project_entries set review='returned' where id=was.id and event is not distinct from was.event and review='awaiting';
    end if;
    return '{}';
  end if;
  if op='add' and data->>'kind'='Event' and data->>'reservation' is not null then
    -- a place they reserved for themselves becomes an event of the project; a member plans nothing else there
    if public.command_request_begin(w,asked,'project_add',md5(data::text)) is not null then return '{"replayed": true}'; end if;
    booked:=public.project_booking_times(w,data);
    if (booked->>'member')::uuid is distinct from me.id then perform public.refuse('DKN01', '{"reason": "booking"}'::jsonb, 'not your booking'); end if;
    if exists(select from public.project_entries x where x.project=p.id and x.reservation=(booked->>'reservation')::uuid) then return public.command_request_end(w,asked,'{"replayed": true}'); end if;
    if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
    perform public.project_fields_check(w,'add',jsonb_build_object('kind','Event','label',data->>'label','worker',me.id)||(booked-'member'));
    insert into public.project_entries(id,workspace_id,project,kind,label,worker,day,at_time,minutes,reservation)
      values(key_id,w,p.id,'Event',data->>'label',me.id,(booked->>'day')::date,(booked->>'at_time')::timestamptz,(booked->>'minutes')::int,(booked->>'reservation')::uuid)
      on conflict do nothing returning * into e;
    if e.id is null then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
    if e.day<p.starts or e.day>p.ends or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
      perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
    end if;
    return public.command_request_end(w,asked,'{}');
  end if;
  if op='add' then
    if data->>'kind' is distinct from 'Time' then perform public.refuse('DKG11', '{"field": "kind", "reason": "unexpected"}'::jsonb, 'a member records time'); end if;
    if public.command_request_begin(w,asked,'project_add',md5(data::text)) is not null then return '{"replayed": true}'; end if;
    e.id:=key_id; e.workspace_id:=w; e.project:=p.id; e.kind:='Time'; e.worker:=me.id;
    e.sell:=(select t.sell from public.project_entries t where t.workspace_id=w and t.project=p.id and t.kind='Partner' and t.worker=me.id
      order by t.sell is null,t.created_datetime desc,t.id limit 1);
    -- without a rate it is time for the business itself until somebody gives it a price
    e.billable:=e.sell is not null;
  else
    if was.id is null and op='remove' and not exists(select from public.project_entries x where x.workspace_id=w and x.project=p.id and x.id=key_id) then
      return '{"replayed": true}'; -- it is out already
    end if;
    select * into e from public.project_entries x where x.id=was.id for update;
    if e.id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "unknown"}'::jsonb, 'no time of yours'); end if;
    was:=e;
  end if;
  if op in ('add','submit') then
    if data ? 'label' then e.label:=data->>'label'; end if;
    if data ? 'day' then e.day:=(data->>'day')::date; end if;
    if data ? 'at_time' then e.at_time:=(data->>'at_time')::timestamptz; end if;
    if data ? 'minutes' then e.minutes:=(data->>'minutes')::int; end if;
    -- the first answer was lost: what is sent stands already
    if op='submit' and e.review is distinct from 'returned' and e is not distinct from was then return '{"replayed": true}'; end if;
  end if;
  if op in ('submit','remove','withdraw') and e.review is null then
    perform public.refuse('DKG11', '{"field": "id", "reason": "posted"}'::jsonb, 'the time was accepted');
  elsif op in ('submit','remove') and e.review='awaiting' then
    perform public.refuse('DKG11', '{"field": "id", "reason": "not_ready", "state": "awaiting"}'::jsonb, 'the time awaits a decision: take it back first');
  elsif op='withdraw' then
    return '{"replayed": true}'; -- it is back already
  elsif op='remove' then
    delete from public.project_entries where id=e.id;
    return '{}';
  end if;
  if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
  perform public.project_fields_check(w,'add',jsonb_build_object('kind','Time','label',e.label,'day',e.day,'minutes',e.minutes,'sell',e.sell,'billable',e.billable or e.sell is not null,'worker',me.id));
  if e.minutes>1440 then perform public.refuse('DKG11', '{"field": "minutes", "reason": "too_large"}'::jsonb, 'a day has 24 hours'); end if;
  if e.day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  e.review:=null;
  e.event:=null;
  if (public.setting_value(w,'project.member_time_review')#>>'{}')::boolean then
    e.review:='awaiting';
    e.event:=gen_random_uuid();
  end if;
  if op='add' then
    insert into public.project_entries(id,workspace_id,project,kind,label,worker,day,at_time,minutes,sell,billable,review,event)
      values(e.id,w,p.id,'Time',e.label,me.id,e.day,e.at_time,e.minutes,e.sell,e.billable,e.review,e.event) on conflict do nothing;
    if not found then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  else
    update public.project_entries set label=e.label,day=e.day,at_time=e.at_time,minutes=e.minutes,review=e.review,event=e.event where id=e.id;
  end if;
  if e.event is not null then
    -- 'submitted' expires after seven days; what is 'created' would be accepted by then
    insert into public.events(id,workspace_id,type,action,actor_member_id,subject_member_id,payload,status)
      values(e.event,w,'project_time','submitted',me.id,me.id,jsonb_build_object('project_id',p.id,'project',p.title,'entry_id',e.id,
        'day',e.day,'minutes',e.minutes,'description',e.label),'pending');
  end if;
  return case when op='add' then public.command_request_end(w,asked,'{}') else '{}' end;
end $function$;
revoke execute on function public.project_member_time(uuid, text, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1552);
