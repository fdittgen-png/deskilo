-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (two new columns; time and events get their worker from who recorded them, nothing else of a row changes)
-- audience: all row readers (no app role reads the table itself; project_work_v1 answers it to whoever may issue invoices)
--
-- Who is on a project's team, and who does what by when.
--
--   * An entry names its worker, a member of the business. 'add' takes it for time, an event and a partner; time and an event
--     that name none belong to the caller, so what an app of the last release files stays on its writer's calendar. An event may
--     be sent with nobody. What a supplier did names the supplier and no member: it is not the work of whoever files it. The time an event becomes is of whom is sent, else of whom the event names, else of the caller.
--   * A partner row names a supplier or a member, one of the two. Neither gets an account, an invitation or a right by it.
--   * An event may have no hour: it is a task of that day.
--   * 'assign', 'done' and 'reopen' say who does an event and when it was done. Each may be sent twice; whoever assigns on an
--     older state is told so (DK409, event_changed). They leave the revision alone, which belongs to the project's form.
--   * The next event of the overview is one that is not done, with its worker; one without an hour counts for its whole day.
--   * On the personal calendar one's own work is what names the person, no longer what the person recorded. Partner rows, which
--     are no dated work, leave it.
--   * Who left the business stays on what names them and is named nowhere anew.

alter table public.project_entries
  add column worker uuid,
  add column done_on date,
  add foreign key (workspace_id, worker) references public.members (workspace_id, id),
  drop constraint project_entries_check,
  drop constraint project_entries_check3,
  add constraint project_entries_purchase_supplier check (kind <> 'Purchase' or supplier is not null),
  add constraint project_entries_one_doer check (supplier is null or worker is null),
  add constraint project_entries_one_partner check (kind <> 'Partner' or supplier is not null or worker is not null),
  add constraint project_entries_no_worker check (kind not in ('Sale', 'Purchase') or worker is null),
  add constraint project_entries_event_supplier check (kind <> 'Event' or supplier is null),
  add constraint project_entries_event_done check (kind = 'Event' or done_on is null);
create index project_entries_by_worker on public.project_entries (workspace_id, worker) where worker is not null;
comment on column public.project_entries.worker is 'The member of the business who does the work, or who is on the team; being named gives no right.';
comment on column public.project_entries.done_on is 'The day an event was done; empty while it is open.';

-- An account is one member of a business. The stamps stay: nobody touched these entries today.
alter table public.project_entries disable trigger zz_system_columns_stamp;
update public.project_entries e set worker = m.id from public.members m
 where m.workspace_id = e.workspace_id and m.user_id = e.created_by_user and m.status = 'active' and not m.is_kiosk
   and e.kind in ('Time', 'Event') and e.supplier is null and e.worker is null;
alter table public.project_entries enable trigger zz_system_columns_stamp;

-- restates 1391
CREATE OR REPLACE FUNCTION public.project_fields_check(w uuid, op text, data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 entry boolean := op in ('add','convert');
 name text := case when entry then 'label' else 'title' end;
 first_day text := case when entry then 'day' else 'starts' end;
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 kept public.freelance_projects; -- the project as it stands: what it has may stay, also after it left the lists
 field text;
 amount numeric;
 wrong jsonb;
begin
 if not entry then select * into kept from public.freelance_projects where workspace_id=w and id=(data->>'id')::uuid; end if;
 wrong:=case
  when coalesce(trim(data->>name),'')='' then jsonb_build_object('field',name,'reason','missing')
  when length(trim(data->>name))>(case when entry then 180 else 90 end) then jsonb_build_object('field',name,'reason','too_long')
  when entry and (data->>'kind' in ('Time','Sale','Purchase','Event','Partner')) is not true then '{"field": "kind", "reason": "unknown"}'
  when data->>first_day is null then jsonb_build_object('field',first_day,'reason','missing')
  when entry and data->>'minutes' is null then '{"field": "minutes", "reason": "missing"}'
  when entry and data->>'kind' in ('Time','Sale') and data->>'sell' is null then '{"field": "sell", "reason": "missing"}'
  when entry and data->>'supplier' is null and (data->>'kind'='Purchase' or data->>'kind'='Partner' and data->>'worker' is null) then '{"field": "supplier", "reason": "missing"}'
  when entry and data->>'kind'='Time' and data->>'supplier' is null and data ? 'worker' and data->>'worker' is null then '{"field": "worker", "reason": "missing"}'
  when entry and data->>'kind' in ('Sale','Purchase') and data->>'worker' is not null then '{"field": "worker", "reason": "unexpected"}'
  when entry and data->>'worker' is not null and data->>'supplier' is not null then '{"field": "worker", "reason": "not_both"}'
  -- a category picked from the list replaces the text beside it, so only a typed one is measured
  when not entry and nullif(data->>'category_id','') is null and length(trim(data->>'category'))>60 then '{"field": "category", "reason": "too_long"}'
  when not entry and (data->>'ends')::date<(data->>'starts')::date then '{"field": "ends", "reason": "before_start"}'
  when not entry and data->>'lead' is not null and (data->>'lead')::uuid is distinct from kept.lead and not exists(select from public.members m
    where m.workspace_id=w and m.id=(data->>'lead')::uuid and m.status='active' and not m.is_kiosk) then '{"field": "lead", "reason": "unknown"}'
  when not entry and data->>'supply' not in ('general','property') then '{"field": "supply", "reason": "unknown"}'
  when not entry and data->>'vat_rate_id' is not null and (data->>'vat_rate_id')::uuid is distinct from kept.vat_rate_id and not exists(select
    from public.vat_rates r where r.workspace_id=w and r.id=(data->>'vat_rate_id')::uuid and r.active) then '{"field": "vat_rate_id", "reason": "unknown"}' end;
 foreach field in array case when entry then array['sell','cost','cost_net','minutes'] else array['hours','budget','cost_budget'] end loop
  exit when wrong is not null;
  amount:=(data->>field)::numeric;
  if field='hours' then amount:=round(amount,2); end if; -- as the column keeps them
  if amount<=0 or amount='NaN' then wrong:=jsonb_build_object('field',field,'reason','not_positive');
  elsif amount>(case field when 'minutes' then 525600 when 'hours' then 99999999 when 'budget' then 999999999999 when 'cost_budget' then 999999999999 else 9999999999 end) then
   wrong:=jsonb_build_object('field',field,'reason','too_large');
  elsif field not in ('hours','minutes') and scale(trim_scale(amount))>digits then
   wrong:=jsonb_build_object('field',field,'reason','precision','digits',digits);
  end if;
 end loop;
 if wrong is not null then perform public.refuse('DKG11', wrong, (wrong->>'field')||' '||(wrong->>'reason')); end if;
end $function$;
revoke execute on function public.project_fields_check(uuid, text, jsonb) from public, anon, authenticated;
comment on function public.project_fields_check(uuid, text, jsonb) is
 'Refuses a project or an entry that cannot be filed, by the name of the field and the reason: DKG11, with the decimals of the currency when an amount has too many. The lead and the rate a project already has may stay after they left the lists. Of a worker it says whether one belongs on that kind of entry; project_work_v1 says who may be named.';

-- restates 1391
CREATE OR REPLACE FUNCTION public.project_overview(w uuid, project uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 minor numeric := power(10, public.currency_minor_digits((select currency_code from public.workspaces where id=w)));
 today date := public.workspace_today(w);
 buys boolean := public.has_permission(w,'managePurchases');
 answer jsonb;
begin
 select * into p from public.freelance_projects where workspace_id=w and id=project_overview.project;
 if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
 with entry as (
  -- an amount is the one its line on a draft comes to: hours to six places times the price, rounded once
  select x.*,round(q.qty*x.sell*minor)::bigint sale,round(q.qty*x.cost_net*minor)::bigint net_cost,d.issued_invoice_id
   from public.project_entries x
   cross join lateral (select case when x.kind='Time' then round(x.minutes/60.0,6) else 1 end qty) q
   left join public.standalone_invoice_drafts d on d.workspace_id=w and d.id=x.invoice
   where x.workspace_id=w and x.project=p.id
 ), issued as materialized (
  -- voided, replaced or credited whole, it stands no longer: nothing of it was sold
  select i.id,public.invoice_still_due_cents(i.id) due,i.voided_at is null and i.settled_by_invoice_id is null and not exists(select
     from public.invoices c where c.workspace_id=w and c.credit_of_invoice_id=i.id and c.voided_at is null having -sum(c.total_cents)>=i.total_cents) stands
   from public.invoices i where i.workspace_id=w and i.id in (select issued_invoice_id from entry)
 ), sold as (
  select e.sale,case when e.invoice is null then case when e.day>today then 'planned' else 'ready' end
    when i.id is null then 'in_review' when not i.stands then 'void' when i.due>0 then 'invoiced' else 'paid' end state
   from entry e left join issued i on i.id=e.issued_invoice_id where e.kind in ('Time','Sale')
 ), sales as (
  select coalesce(sum(sale) filter (where state='planned'),0) planned,coalesce(sum(sale) filter (where state='ready'),0) ready,
    coalesce(sum(sale) filter (where state='in_review'),0) in_review,coalesce(sum(sale) filter (where state='invoiced'),0) invoiced,
    coalesce(sum(sale) filter (where state='paid'),0) paid,coalesce(sum(sale) filter (where state not in ('planned','void')),0) done,
    nullif(count(*) filter (where state='void'),0) on_void_invoice from sold
 ), costs as (
  select coalesce(sum(net_cost),0) net,count(cost) with_vat from entry where kind in ('Time','Sale','Purchase') and day<=today
 )
 select jsonb_build_object('hours_planned',p.hours,'minutes_posted',(select coalesce(sum(minutes),0) from entry where kind='Time' and day<=today),
   'sales_budget',round(p.budget*minor),'budget_state',case when s.done>p.budget*minor then 'over' when p.budget is not null then 'within' end,
   'sales',jsonb_build_object('planned',s.planned,'ready',s.ready,'in_review',s.in_review,'invoiced',s.invoiced,'paid',s.paid),
   'on_void_invoice',s.on_void_invoice,'unpaid',(select coalesce(sum(due),0) from issued where stands),
   -- an event without an hour is a task of its whole day, and stands before the hours of that day
   'next',(select jsonb_build_object('id',id,'label',label,'day',day,'at_time',at_time,'minutes',minutes,'worker',worker)
     from entry where kind='Event' and done_on is null and case when at_time is null then day>=today else at_time>=now() end
     order by day,at_time nulls first,id limit 1))
  ||case when buys then jsonb_build_object('cost_budget',round(p.cost_budget*minor),'cost',c.net,'costs_with_vat',c.with_vat,
   'margin',case when c.with_vat=0 then s.done-c.net end,
   'cost_state',case when c.net>p.cost_budget*minor then 'over' when p.cost_budget is not null then 'within' end) else '{}' end
  into answer from sales s,costs c;
 return jsonb_strip_nulls(answer); -- what nobody planned, and a margin that would be wrong, have no key
end $function$;
revoke execute on function public.project_overview(uuid, uuid) from public, anon, authenticated;
comment on function public.project_overview(uuid, uuid) is
 'Where a project stands: the hours up to today, sales by how far they are, what is unpaid, the next event that is not done and, only for whoever may manage purchases, cost and margin. Amounts are whole minor units before VAT; only unpaid includes it. Unpaid is what the receivables still expect on the invoices the project''s work is on: an invoice that carries lines of something else as well counts whole. Work on an invoice that was voided or credited whole is in no sum and counted apart; one credited in part stays as it is. The sales count a partner''s work too, also for somebody the list does not show it to. An event without an hour is next for its whole day. For project_work_v1, which checks the right to ask; it writes nothing and takes no lock.';

-- restates 1391: 30 of 194 lines change
CREATE OR REPLACE FUNCTION public.project_work_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 n public.freelance_projects;
 seen int := (data->>'expected_revision')::int;
 buys boolean := public.has_permission(w,'managePurchases'); -- asked once, also for a book of thousands of entries
 e public.project_entries;
 me public.members;
 sid uuid := (data->>'supplier')::uuid;
 wid uuid := (data->>'worker')::uuid;
 employed boolean := exists(select from public.members m where m.workspace_id=w and m.id=wid and m.status='active' and not m.is_kiosk);
 key_id uuid := (data->>'id')::uuid;
 qty numeric;
 sale jsonb;
 buy jsonb;
 zone_name text;
 draft_lines jsonb;
 last_day date;
 digits int;
 -- what was sent, and the request it is: an app that lost the answer sends both again. The id of the row alone would not do:
 -- a converted event keeps the id its own 'add' was asked with. A convert names its content too, so somebody who converts
 -- the same event with other values is told that it changed, not that the request is another one.
 content text := md5(data::text);
 asked uuid := case op when 'invoice' then (data->>'request_id')::uuid
  when 'convert' then md5(op||':'||key_id||':'||content)::uuid else md5(op||':'||key_id)::uuid end;
 kept jsonb;
begin
 me:=public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op not in ('list','draft','overview') then perform public.command_actor(w,'issueInvoices','standaloneInvoicing'); end if;
 if op in ('create','update') and data ? 'cost_budget' and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('create','add','convert','remove') and key_id is null then
  perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required');
 end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(case when buys then to_jsonb(a)
      else to_jsonb(a)-'cost_budget' end order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   'entries',(select coalesce(jsonb_agg(case when buys then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end order by day desc,at_time),'[]') from public.project_entries b where workspace_id=w and (b.supplier is null or buys)));
 elsif op='overview' then
  return public.project_overview(w,(data->>'project')::uuid);
 elsif op='create' then
  if public.command_request_begin(w,asked,'project_create',content) is not null then return '{"replayed": true}'; end if;
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id,lead,supply,vat_rate_id,cost_budget) values(key_id,w,(data->>'customer')::uuid,data->>'title',nullif(btrim(data->>'category'),''),
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid,
   (data->>'lead')::uuid,data->>'supply',(data->>'vat_rate_id')::uuid,(data->>'cost_budget')::numeric)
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
  if seen<>p.revision then
   -- a category is kept under its name in the list: one that was typed stands there with its id, one that was picked with its label
   if n.category_id=p.category_id or (n.category_id is null and lower(n.category)=lower(btrim(p.category))) then
    n.category_id:=p.category_id; n.category:=p.category;
   end if;
   if p.revision=seen+1 and n is not distinct from p then return jsonb_build_object('replayed',true,'revision',p.revision); end if;
   raise exception 'the project changed' using errcode = 'DK409', detail = '{"reason": "project_changed"}';
  end if;
  update public.freelance_projects set customer=n.customer,title=n.title,category=n.category,category_id=n.category_id,starts=n.starts,ends=n.ends,
   hours=n.hours,budget=n.budget,lead=n.lead,supply=n.supply,vat_rate_id=n.vat_rate_id,cost_budget=n.cost_budget,revision=revision+1
   where id=p.id returning * into p;
  perform public.refuse('DKG11', jsonb_build_object('field','day','reason','outside_project','entries',o.n),
   'entries lie outside the project dates')
   from (select count(*) n from public.project_entries x where x.workspace_id=w and x.project=p.id
    and (x.day<p.starts or x.day>p.ends)) o where o.n>0;
  return case when seen is null then '{}' else jsonb_build_object('revision',p.revision) end;
 end if;
 select * into strict p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 if op='invoice' then
  if asked is not null then kept:=public.command_request_begin(w,asked,'project_invoice',md5(p.id::text)); end if;
  if kept is not null then
   sale:=public.project_draft_answer(w,(kept->>'draft_id')::uuid);
   if sale is null then perform public.refuse('DKG11', '{"field": "draft", "reason": "unknown"}'::jsonb, 'the draft is gone'); end if;
   return sale||'{"replayed": true}';
  end if;
  digits:=public.currency_minor_digits((select currency_code from public.workspaces where id=w));
  -- every open time and sale of the project the person may bill: the time first, then the sales, each as it was done
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('description',p.title||' · '||x.label,
     'quantity',(case when x.kind='Time' then round(x.minutes/60.0,6) else 1 end)::text,'unit_price',round(x.sell,greatest(digits,scale(trim_scale(x.sell))))::text,
     'basis','net','base_quantity','1','supply',coalesce(p.supply,'general'),'vat_rate_id',p.vat_rate_id,
     'unit',case when x.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
      else '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb end))
    order by x.kind desc,x.day,x.at_time nulls last,x.id),'[]'::jsonb),max(x.day)
   into draft_lines,last_day
   from public.project_entries x where x.workspace_id=w and x.project=p.id and x.kind in ('Time','Sale')
    and x.invoice is null and x.bill is null and (x.supplier is null or buys);
  if jsonb_array_length(draft_lines)=0 then perform public.refuse('DKG11', '{"field": "entries", "reason": "none_open"}'::jsonb, 'nothing open to invoice'); end if;
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,last_day,null,'','',draft_lines);
  for e in select * from public.project_entries x where x.workspace_id=w and x.project=p.id and x.kind in ('Time','Sale')
    and x.invoice is null and x.bill is null and (x.supplier is null or buys) loop
   buy:=null;
   if e.supplier is not null then
    buy:=public.save_purchase_draft_v1(w,gen_random_uuid(),null,jsonb_build_object('kind','bill','supplier_id',e.supplier,
     'service_from',e.day,'service_to',e.day,'lines',jsonb_build_array(public.project_bill_line(p.title,e))));
   end if;
   update public.project_entries set invoice=(sale->>'draft_id')::uuid,bill=(buy->>'purchase_id')::uuid where id=e.id;
  end loop;
  if asked is not null then perform public.command_request_end(w,asked,jsonb_build_object('draft_id',sale->'draft_id')); end if;
  return public.project_draft_answer(w,(sale->>'draft_id')::uuid);
 end if;
 if op in ('add','convert') then
  if sid is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if public.command_request_begin(w,asked,'project_'||op,content) is not null then return '{"replayed": true}'; end if;
  if op='convert' then
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time' returning * into e;
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  -- a worker who left may stay on the time their event becomes
  if wid is not null and wid is distinct from e.worker and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
  if data->>'kind' in ('Time','Event') and sid is null and not data ? 'worker' then wid:=coalesce(e.worker,case when not me.is_kiosk then me.id end); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,worker,day,at_time,minutes,sell,cost,cost_net)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric)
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
   update public.project_entries set worker=wid where id=e.id;
   return '{}';
  end if;
  last_day:=case when op='done' then coalesce((data->>'day')::date,public.workspace_today(w)) end;
  if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if (e.done_on is null)=(last_day is null) then return '{"replayed": true}'; end if; -- the first day stays
  update public.project_entries set done_on=last_day where id=e.id;
  return '{}';
 end if;
 if op='remove' and e.invoice is null and e.bill is null then
  delete from public.project_entries where id=e.id;
  return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  return public.project_draft_answer(w,e.invoice);
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 if e.invoice is not null or e.bill is not null then return '{}'; end if;
 qty:=case when e.kind='Time' then round(e.minutes/60.0,6) else 1 end;
 if e.kind<>'Purchase' then
  digits:=public.currency_minor_digits((select currency_code from public.workspaces where id=w));
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,e.day,null,'','',jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
   'description',p.title||' · '||e.label,'quantity',qty::text,'unit_price',round(e.sell,greatest(digits,scale(trim_scale(e.sell))))::text,'basis','net','base_quantity','1',
   'supply',coalesce(p.supply,'general'),'vat_rate_id',p.vat_rate_id,
   'unit',case when e.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
    else '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb end))));
 end if;
 if e.supplier is not null then
  buy:=public.save_purchase_draft_v1(w,gen_random_uuid(),null,jsonb_build_object('kind','bill','supplier_id',e.supplier,
   'service_from',e.day,'service_to',e.day,'lines',jsonb_build_array(public.project_bill_line(p.title,e))));
 end if;
 update public.project_entries set invoice=(sale->>'draft_id')::uuid,bill=(buy->>'purchase_id')::uuid where id=e.id;
 return '{}';
end $function$;
revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;
comment on function public.project_work_v1(uuid, text, jsonb) is
 'The one door of the project book: reads it, says where a project stands, and files, changes, bills and removes projects and entries; an event is assigned to a member, done and opened again. A request sent again after a lost answer is answered as replayed and changes nothing; a save on an older state of the project or of an event''s worker is refused. A draft states the project''s kind of service and rate on each line. Whom an entry names gets no right by it.';

-- restates 1375
CREATE OR REPLACE FUNCTION public.me_own_work(p_me uuid, p_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.project_entries e join public.members m on m.workspace_id = e.workspace_id and m.id = e.worker
                  where e.id = case when p_key ~ '^project:[0-9a-f-]{36}$' then substr(p_key, 9)::uuid end
                    and e.kind in ('Time', 'Event') and e.supplier is null and m.user_id = p_me)
$function$;
revoke execute on function public.me_own_work(uuid, text) from public, anon, authenticated;
comment on function public.me_own_work(uuid, text) is
 'Whether an entry of a project on the personal calendar is the person''s own work: time or an event that names them as its worker, whoever recorded it. What a supplier does, a sale and a place on the team are not.';

-- restates 1335: 1 of 149 lines change
CREATE OR REPLACE FUNCTION public.me_calendar_page(p_me uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_after_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_key text DEFAULT NULL::text, p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 200), 1), 500);
  v_items jsonb;
  v_count integer;
  v_last jsonb;
begin
  with mine as (
    select m.id, m.workspace_id from public.members m
     where m.user_id = p_me and m.status = 'active' and not m.is_kiosk
  ),
  received as (
    select distinct g.workspace_id, g.financial_subject_id from public.billing_access_grants g
     where g.principal_user_id = p_me and g.accepted_at is not null and g.revoked_at is null
       and not exists (select 1 from mine where mine.workspace_id = g.workspace_id)
  ),
  items as (
    select 'booking'::text as kind, r.id, r.workspace_id, true as member, r.starts_at as at, r.ends_at as until,
           coalesce(r.space_label, '') as title, r.status as state, null::integer as amount_minor, null::text as currency,
           null::text as number
      from public.reservations r join mine on mine.id = r.member_id
     where r.status <> 'cancelled' and r.starts_at < p_to and r.ends_at > p_from
    union all
    select 'class', b.id, s.workspace_id, mine.id is not null, s.starts_at, s.ends_at, coalesce(sv.name, ''), b.state, null, null, null
      from public.session_bookings b left join mine on mine.id = b.member_id
      left join public.class_guest_keys g on g.member_id=b.member_id and g.account_id=p_me
        and g.member_id=public.class_guest_of(g.workspace_id,p_me)
      join public.sessions s on s.id = b.session_id
      left join public.services sv on sv.id = s.service_id
     where (mine.id is not null or g.account_id is not null) and b.state <> 'cancelled' and s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'request', e.id, e.workspace_id, true, e.created_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status = 'pending' and e.created_at >= p_from and e.created_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'decision', e.id, e.workspace_id, true, e.decided_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status <> 'pending' and e.decided_at >= p_from and e.decided_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'invoice', i.id, i.workspace_id, false, i.issued_at, null, i.title, 'issued', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and i.number <> '' and i.issued_at >= p_from and i.issued_at < p_to
    union all
    select 'invoice_due', i.id, i.workspace_id, false, (i.due_on::timestamp at time zone w.timezone), null, i.title,
           'due', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
      join public.workspaces w on w.id = i.workspace_id
     where i.voided_at is null and i.number <> '' and i.due_on is not null
       and (i.due_on::timestamp at time zone w.timezone) >= p_from and (i.due_on::timestamp at time zone w.timezone) < p_to
    union all
    select 'reminder', rm.id, i.workspace_id, false, rm.sent_at, null, i.title, 'level ' || rm.level, null, null, i.number
      from public.invoice_reminders rm join public.invoices i on i.id = rm.invoice_id
      join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and rm.sent_at >= p_from and rm.sent_at < p_to
    union all
    -- #4735 M3: the person's own meetings, those they organise and those they were invited to and did not decline; a
    -- meeting called off stays, said so, so that every invitee learns it. A meeting belongs to no business.
    select 'meeting', mt.id, null::uuid, true, mt.starts_at, mt.ends_at, mt.title,
           case when mt.cancelled_at is not null then 'cancelled'
                when mt.organiser = p_me then 'organiser'
                else coalesce(gu.answer, 'pending') end,
           null, null, null
      from public.me_meetings mt
      left join public.me_meeting_guests gu on gu.meeting_id = mt.id and gu.user_id = p_me
     where (mt.organiser = p_me or (gu.user_id is not null and gu.answer <> 'declined'
                                    and not public.account_blocked_between(mt.organiser, p_me)))
       and mt.starts_at < p_to and mt.ends_at > p_from
  ),
  -- the project books the person may read, with their business's clock, and whether a partner's work is theirs to read
  books as (
    select mine.workspace_id, w.timezone, public.member_has_permission(mine.id, 'managePurchases') as purchases
      from mine join public.workspaces w on w.id = mine.workspace_id
     where public.project_book_readable_by(mine.id)
  ),
  -- what a project puts on a calendar: its work, at its hour or for the whole day, its first day and its last. The id is the
  -- project's, which a tap opens; the key names the entry or the day, so it stays when the date moves.
  project_dates as (
    select e.project, b.workspace_id, b.timezone, e.at_time, e.minutes, e.day, e.label as title, 'entry'::text as state,
           'project:' || e.id::text as key
      from public.project_entries e join books b on b.workspace_id = e.workspace_id
     where e.kind <> 'Partner' and (e.supplier is null or b.purchases)
    union all
    select p.id, b.workspace_id, b.timezone, null, null, p.starts, p.title, 'first', 'project:' || p.id::text || ':first'
      from public.freelance_projects p join books b on b.workspace_id = p.workspace_id
    union all
    select p.id, b.workspace_id, b.timezone, null, null, p.ends, p.title, 'last', 'project:' || p.id::text || ':last'
      from public.freelance_projects p join books b on b.workspace_id = p.workspace_id
     where p.ends is not null
  ),
  dated as (
    select it.*, null::text as role, false as all_day, null::date as own_day, it.kind || ':' || it.id::text as key from items it
    union all
    -- the classes the person leads, each once; teaching one comes before organising it
    select 'teaching', s.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), s.state, null, null, null,
           led.role, false, null, 'teaching:' || s.id::text
      from (select l.session_id, max(l.role) as role from mine
              join public.session_practitioners p on p.member_id = mine.id
              join public.session_leaders l on l.practitioner_id = p.id
             group by l.session_id) led
      join public.sessions s on s.id = led.session_id
      left join public.services sv on sv.id = s.service_id
     where s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'project', d.project, d.workspace_id, true, d.at_time, d.at_time + make_interval(mins => d.minutes), d.title, d.state,
           null, null, null, null, false, null, d.key
      from project_dates d
     where d.at_time is not null and d.at_time < p_to and d.at_time + make_interval(mins => d.minutes) > p_from
    union all
    -- An all-day date is a day, not an hour. The period is the reader's, whose clock is not known here: every day that can
    -- touch it between the clocks of UTC-12 and UTC+14 is answered with its day, and the reader keeps the days of theirs.
    select 'project', d.project, d.workspace_id, true, d.day::timestamp at time zone d.timezone, null, d.title, d.state,
           null, null, null, null, true, d.day, d.key
      from project_dates d
     where d.at_time is null
       and (d.day::timestamp at time zone 'UTC') - make_interval(hours => 14) < p_to
       and (d.day::timestamp at time zone 'UTC') + make_interval(hours => 36) > p_from
  ),
  page as (
    select it.* from dated it
     where p_after_at is null or (it.at, it.key) > (p_after_at, coalesce(p_after_key, ''))
     order by it.at, it.key
     limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'business_id', p.workspace_id, 'business', coalesce(w.name, ''), 'member', p.member,
           'at', p.at, 'until', p.until, 'title', p.title, 'state', p.state, 'amount_minor', p.amount_minor,
           'currency', p.currency, 'number', p.number, 'key', p.key,
           'role', p.role, 'all_day', p.all_day,
           'day', coalesce(p.own_day, (p.at at time zone coalesce(w.timezone, 'UTC'))::date)) order by p.at, p.key), '[]'::jsonb),
         count(*)
    into v_items, v_count
    from page p left join public.workspaces w on w.id = p.workspace_id;

  if v_count > v_limit then
    v_items := v_items - v_limit;
    v_last := v_items -> (v_limit - 1);
    return jsonb_build_object('items', v_items,
                              'next', jsonb_build_object('at', v_last ->> 'at', 'key', v_last ->> 'key'));
  end if;
  return jsonb_build_object('items', v_items, 'next', null);
end;
$function$;
revoke execute on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer) from public, anon, authenticated;
comment on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer) is
 'What the person''s calendar shows between two moments, page by page: their bookings, classes, requests, invoices and meetings, and of the project books they may read the dated work, done or not, with each project''s first and last day. Who is on a project''s team is no date.';

select public.set_deskilo_schema_version(1392);
