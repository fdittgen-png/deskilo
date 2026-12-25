-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (five new columns, empty or 1 on every project there is; nothing is removed)
-- audience: all row readers (no app role reads the table itself; project_work_v1 answers it, the cost budget only to
-- whoever may manage purchases)
--
-- A project says who leads it, how its services are taxed and what it may cost.
--
--   * 'create' and 'update' take lead, supply, vat_rate_id and cost_budget. 'update' changes one of them only when its key is
--     sent: an app of the last release that saves a project erases nothing.
--   * Every 'update' raises the revision. With expected_revision a save on an older state is refused (DK409,
--     project_changed), and the same save sent again after a lost answer says {"replayed": true} with the revision it made.
--     Without expected_revision the answer is what it was.
--   * A lead who is no active member of the business, a kind of service other than general or property, a rate of another
--     business or one switched off, and a cost budget the currency cannot hold are refused by the name of the field. What a
--     project already has may stay after the member left or the rate was switched off.
--   * The lines of a sales draft made by 'invoice' or 'bill' carry the project's kind of service, and its rate when it has
--     one; without one the business's default rate applies, as before. A project computes no VAT, and the bill to a supplier
--     is what it was.
--   * Only whoever may manage purchases sends or reads the cost budget.
--   * 'overview' answers where a project stands: hours, sales by how far they are, what is unpaid, the next event, and cost
--     and margin for whoever may manage purchases. It writes nothing; an assistant may read it, as it may read the list.

alter table public.freelance_projects
  add column lead uuid,
  add column supply text check (supply in ('general', 'property')),
  add column vat_rate_id uuid references public.vat_rates (id),
  add column cost_budget numeric(16,4) check (cost_budget > 0),
  add column revision integer not null default 1,
  add foreign key (workspace_id, lead) references public.members (workspace_id, id);
comment on column public.freelance_projects.lead is 'The member of the business who leads the project; being the lead gives no right.';
comment on column public.freelance_projects.supply is 'The kind of service its invoice lines state: general, or property for work on a building or land. Empty reads as general.';
comment on column public.freelance_projects.vat_rate_id is 'The rate its invoice lines ask for; empty means the default rate of the business.';
comment on column public.freelance_projects.cost_budget is 'What the project may cost before VAT, for whoever manages purchases.';
comment on column public.freelance_projects.revision is 'Goes up with every save of the project; a save names the one it read.';

create trigger vat_rate_in_business before insert or update of vat_rate_id, workspace_id on public.freelance_projects
  for each row execute function public.vat_rate_in_business('vat_rate_id', 'workspace_id');

-- restates 1386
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
  when entry and data->>'kind' in ('Partner','Purchase') and data->>'supplier' is null then '{"field": "supplier", "reason": "missing"}'
  when entry and data->>'kind'='Event' and data->>'at_time' is null then '{"field": "at_time", "reason": "missing"}'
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
comment on function public.project_fields_check(uuid, text, jsonb) is
 'Refuses a project or an entry that cannot be filed, by the name of the field and the reason: DKG11, with the decimals of the currency when an amount has too many. The lead and the rate a project already has may stay after they left the lists.';
revoke execute on function public.project_fields_check(uuid, text, jsonb) from public, anon, authenticated;

create function public.project_overview(w uuid, project uuid)
 returns jsonb language plpgsql stable set search_path to 'public'
as $function$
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
   'next',(select jsonb_build_object('id',id,'label',label,'day',day,'at_time',at_time,'minutes',minutes)
     from entry where kind='Event' and at_time>=now() order by at_time,id limit 1))
  ||case when buys then jsonb_build_object('cost_budget',round(p.cost_budget*minor),'cost',c.net,'costs_with_vat',c.with_vat,
   'margin',case when c.with_vat=0 then s.done-c.net end,
   'cost_state',case when c.net>p.cost_budget*minor then 'over' when p.cost_budget is not null then 'within' end) else '{}' end
  into answer from sales s,costs c;
 return jsonb_strip_nulls(answer); -- what nobody planned, and a margin that would be wrong, have no key
end $function$;
comment on function public.project_overview(uuid, uuid) is
 'Where a project stands: the hours up to today, sales by how far they are, what is unpaid, the next event and, only for whoever may manage purchases, cost and margin. Amounts are whole minor units before VAT; only unpaid includes it. Unpaid is what the receivables still expect on the invoices the project''s work is on: an invoice that carries lines of something else as well counts whole. Work on an invoice that was voided or credited whole is in no sum and counted apart; one credited in part stays as it is. The sales count a partner''s work too, also for somebody the list does not show it to. For project_work_v1, which checks the right to ask; it writes nothing and takes no lock.';
revoke execute on function public.project_overview(uuid, uuid) from public, anon, authenticated;

-- restates 1386: 47 of 168 lines change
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
 sid uuid := (data->>'supplier')::uuid;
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
 perform public.issuing_member(w);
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
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time';
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,day,at_time,minutes,sell,cost,cost_net)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,(data->>'day')::date,(data->>'at_time')::timestamptz,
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
 'The one door of the project book: reads it, says where a project stands, and files, changes, bills and removes projects and entries. A request sent again after a lost answer is answered as replayed and changes nothing; a save on an older state of the project is refused. A draft states the project''s kind of service and rate on each line.';

select public.set_deskilo_schema_version(1387);
