-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new columns with a default or empty; an app of the last release invoices what is ready, as before, and is offered work again whose line left its draft)
-- audience: all row readers (no app role reads the tables themselves; project_work_v1 answers them to whoever may issue invoices)
--
-- Who invoices a project chooses the work that goes on this invoice.
--
--   * An entry names its own line of the draft, no longer the draft alone. Work whose line was taken out of the draft is ready
--     again; work on an issued invoice stays invoiced, also when that invoice is voided or credited. An entry of before this
--     release names no line and follows its draft as a whole.
--   * One function says how far an entry is; the list, the overview, the invoice, the bill and the removal all ask it.
--   * 'invoice' takes the entries that were chosen, or refuses and names each one that is not ready, with the draft it is in.
--     Work of days with two VAT rates does not go on one invoice, which has one tax point.
--   * The work of one supplier becomes one bill draft with a line each; the open draft of this project takes the next lines.
--     Without the bill the work is invoiced all the same, and the bill can be made later. 'bill', asked for one entry, opens a
--     bill draft of its own, as before.
--   * A sale has a quantity, a unit and an item of the business; with an item its line goes out as goods and leaves the stock.
--   * Work that is not billable is no sale; its cost counts. Whoever may issue invoices says so ('set_billable') until the work
--     stands on a draft.
--   * A project is closed ('close_project') once none of its work is ready or in review. It takes no new work and no invoice
--     until it is opened again ('reopen_project').

alter table public.project_entries
  add column billable boolean not null default true,
  add column invoice_line uuid,
  add column quantity numeric,
  add column unit text,
  add column item uuid,
  add column variant uuid,
  add foreign key (workspace_id, item) references public.services (workspace_id, id),
  add foreign key (item, variant) references public.item_variants (item_id, id),
  -- the bounds of an invoice line; the upper one also refuses NaN, which is greater than every number
  add constraint project_entries_quantity check (quantity > 0 and quantity < 1000000000000 and scale(trim_scale(quantity)) <= 6),
  add constraint project_entries_unit check (char_length(btrim(unit)) between 1 and 20),
  add constraint project_entries_goods_sale check (kind = 'Sale' or num_nonnulls(quantity, unit, item, variant) = 0),
  add constraint project_entries_variant_item check (variant is null or item is not null),
  add constraint project_entries_billable_kind check (billable or kind in ('Time', 'Sale'));
create index project_entries_by_item on public.project_entries (workspace_id, item) where item is not null;
comment on column public.project_entries.billable is 'Whether the customer is invoiced for this time or sale; its cost counts either way.';
comment on column public.project_entries.invoice_line is 'The line of the draft this work stands on; empty on work that was put on a draft before lines were kept.';
comment on column public.project_entries.quantity is 'How many units a sale has; empty is one. The price and the cost are those of one unit.';
comment on column public.project_entries.unit is 'The unit of the quantity of a sale; empty is the item''s own, or a piece.';
comment on column public.project_entries.item is 'The item of the business that was sold; it leaves the stock with the invoice.';
comment on column public.project_entries.variant is 'The variant of the item that was sold.';
alter table public.freelance_projects add column closed_on date;
comment on column public.freelance_projects.closed_on is 'The day the project was closed; empty while it is open.';

create function public.project_entry_state(w uuid, only_project uuid default null)
 returns table (entry uuid, state text)
 language sql stable
 set search_path to 'public'
as $function$
 -- the lines of the drafts are read once for all entries, not once for each: 'in', not a join, which a planner without figures runs line by line
 with work as materialized (
  select x.id,x.billable,x.invoice_line,d.id draft,d.status from public.project_entries x
   left join public.standalone_invoice_drafts d on d.workspace_id=w and d.id=x.invoice
   where x.workspace_id=w and x.kind in ('Time','Sale') and (only_project is null or x.project=only_project)
 )
 select x.id,case when x.draft is not null and (x.invoice_line is null or (x.draft,x.invoice_line::text) in (
   -- compared as text: a caller's own line id need not be a uuid
   select d.id,lower(l->>'line_id') from public.standalone_invoice_drafts d cross join lateral jsonb_array_elements(d.lines) l
    where d.workspace_id=w and d.id in (select draft from work where invoice_line is not null))) then case x.status when 'issued' then 'invoiced' else 'in_review' end
   when x.billable then 'ready' else 'not_billable' end from work x
$function$;
revoke execute on function public.project_entry_state(uuid, uuid) from public, anon, authenticated;
comment on function public.project_entry_state(uuid, uuid) is
 'How far each time and sale of a business, or of one project, is: ready to invoice; in_review while its line is in an unissued draft; invoiced once that draft was issued, also when the invoice was voided or credited since; not_billable. Work whose line was taken out of its draft is ready again. Other kinds of entries have no state and no row.';

-- restates 1318
CREATE OR REPLACE FUNCTION public.project_bill_line(title text, e project_entries)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 qty numeric := case when e.kind='Time' then round(e.minutes/60.0,6) else coalesce(e.quantity,1) end;
 minor numeric := power(10, public.currency_minor_digits((select x.currency_code from public.workspaces x where x.id=e.workspace_id)));
 line jsonb := jsonb_build_object('description',title||' · '||e.label,'quantity',qty,'unit',case when e.kind='Time' then 'hour' else coalesce(e.unit,'piece') end);
 net bigint;
 gross bigint;
 rate numeric;
begin
 if e.cost_net is null then return line||jsonb_build_object('gross_cents',round(e.cost*minor*qty)); end if;
 net:=round(e.cost_net*minor*qty);
 rate:=coalesce(
  (select l.tax_rate_percent from public.purchase_lines l
    join public.purchase_documents d on d.workspace_id=l.workspace_id and d.id=l.purchase_id
   where d.workspace_id=e.workspace_id and d.supplier_id=e.supplier and d.kind='bill' and d.state in ('pending','approved')
    and l.tax_rate_percent is not null order by d.created_datetime desc,l.line_no limit 1),
  public.vat_rate_percent_at(public.workspace_default_vat_rate_id(e.workspace_id),e.day));
 if rate is null then return line||jsonb_build_object('gross_cents',net); end if;
 gross:=round(net*(100+rate)/100);
 return line||jsonb_build_object('gross_cents',gross,'net_cents',net,'tax_cents',gross-net,'tax_rate_percent',rate);
end $function$;
revoke execute on function public.project_bill_line(text, public.project_entries) from public, anon, authenticated;
comment on function public.project_bill_line(text, public.project_entries) is
 'The line of a supplier''s bill for one entry: its hours, or the quantity of what was bought, at the cost of one. A cost before VAT gets the rate the supplier''s last bill stated, else the business''s own; a cost with VAT stays the amount of the line, its VAT not stated.';

create function public.project_invoice_entries(w uuid, op text, data jsonb, p public.freelance_projects, buys boolean)
 returns jsonb
 language plpgsql
 set search_path to 'public'
as $function$
declare
 asked uuid := case when op='invoice' then (data->>'request_id')::uuid end;
 -- the same choice is the same request, in whatever order it was sent
 chosen uuid[] := case when op='bill' then array[(data->>'id')::uuid]
  else array(select distinct x::uuid from jsonb_array_elements_text(data->'entries') x order by 1) end;
 sold uuid[]; -- those of them that go on the draft
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 taxed boolean := (select coalesce(vat_regime,'not_subject')<>'not_subject' from public.workspaces where id=w);
 kept jsonb;
 wrong jsonb;
 days jsonb;
 draft_lines jsonb;
 line_ids jsonb;
 last_day date;
 sale jsonb;
 work record;
 bill public.purchase_documents;
 bills jsonb := '[]';
begin
 if op='bill' then
  sold:=array(select s.entry from public.project_entry_state(w,p.id) s where s.entry=any(chosen) and s.state='ready');
 else
  if asked is not null then kept:=public.command_request_begin(w,asked,'project_invoice',md5(p.id::text||case when data ? 'entries' then chosen::text else '' end)); end if;
  if kept is not null then
   sale:=public.project_draft_answer(w,(kept->>'draft_id')::uuid);
   if sale is null then perform public.refuse('DKG11', '{"field": "draft", "reason": "unknown"}'::jsonb, 'the draft is gone'); end if;
   return sale||case when buys then jsonb_build_object('bills',coalesce(kept->'bills','[]')) else '{}' end||'{"replayed": true}';
  end if;
  if cardinality(chosen)>100 then perform public.refuse('DKG11', '{"field": "entries", "reason": "too_many", "most": 100}'::jsonb, 'an invoice takes a hundred lines'); end if;
  if data ? 'entries' then
   -- who may not manage purchases learns of a supplier's work that it is one, not how far it is
   select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',c.id,'state',t.state,'draft',case when t.state in ('in_review','invoiced') then x.invoice end)) order by c.id)
    into wrong
    from unnest(chosen) c(id) left join public.project_entries x on x.workspace_id=w and x.project=p.id and x.id=c.id
     left join public.project_entry_state(w,p.id) s on s.entry=x.id
     cross join lateral (select case when s.state is null then 'unknown' when x.supplier is not null and not buys then 'supplier' else s.state end state) t
    where t.state<>'ready';
   if wrong is not null then perform public.refuse('DKG11', jsonb_build_object('field','entries','reason','not_ready','entries',wrong), 'not every entry is ready to invoice'); end if;
  else
   chosen:=array(select x.id from public.project_entries x join public.project_entry_state(w,p.id) s on s.entry=x.id
    where x.workspace_id=w and s.state='ready' and (x.supplier is null or buys) order by x.day,x.id limit 100);
  end if;
  if cardinality(chosen)=0 then perform public.refuse('DKG11', '{"field": "entries", "reason": "none_open"}'::jsonb, 'nothing open to invoice'); end if;
  sold:=chosen;
 end if;
 if cardinality(sold)>0 then
  -- the time first, then the sales, each as it was done; an item with a rate of its own keeps it, else the project's holds
  with entry as materialized (
   select x.*,gen_random_uuid() line,r.rate,coalesce(x.unit,i.inventory_unit,'piece') sold_in
    from public.project_entries x left join public.services i on i.workspace_id=w and i.id=x.item
     cross join lateral (select coalesce(i.vat_rate_id,public.item_rate_in_force(w,i.id,'vat_rate_id'),p.vat_rate_id) rate) r
    where x.workspace_id=w and x.id=any(sold)
  ), percent as (
   select r.id rate,public.vat_rate_percent_at(r.id,e.day) percent,min(e.day) first_day from entry e
    cross join lateral (select coalesce(e.rate,public.workspace_default_vat_rate_id(w)) id) r where taxed group by 1,2
  )
  select (select jsonb_agg(distinct first_day order by first_day) from percent where rate in (select rate from percent group by rate having count(percent)>1)),
    jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line_id',e.line,'description',p.title||' · '||e.label,
     'quantity',(case when e.kind='Time' then round(e.minutes/60.0,6) else coalesce(e.quantity,1) end)::text,
     'unit_price',round(e.sell,greatest(digits,scale(trim_scale(e.sell))))::text,'basis','net','base_quantity','1',
     'supply',case when e.item is null then coalesce(p.supply,'general') else 'goods' end,'item_id',e.item,'variant_id',e.variant,'vat_rate_id',e.rate,
     'unit',case when e.kind='Time' then '{"code":"hour","label":"h","un_ece_code":"HUR"}'::jsonb
      when e.sold_in='piece' then '{"code":"piece","label":"pc","un_ece_code":"C62"}'::jsonb
      else jsonb_build_object('code',e.sold_in,'label',e.sold_in,'un_ece_code',
       coalesce((select u.un_ece_code from public.workspace_units u where u.workspace_id=w and u.code=e.sold_in),'')) end))
     order by e.kind desc,e.day,e.at_time nulls last,e.id),
    jsonb_object_agg(e.id,e.line),max(e.day)
   into days,draft_lines,line_ids,last_day from entry e;
  if days is not null then perform public.refuse('DKG11', jsonb_build_object('field','entries','reason','mixed_rates','days',days), 'the VAT rate changed between these days'); end if;
  sale:=public.save_standalone_invoice_draft_v1(w,null,null,p.customer,last_day,null,'','',draft_lines);
  update public.project_entries x set invoice=(sale->>'draft_id')::uuid,invoice_line=(line_ids->>x.id::text)::uuid where x.workspace_id=w and x.id=any(sold);
 end if;
 if buys and (op='bill' or coalesce((data->>'bills')::boolean,true)) then
  for work in select x.supplier,min(x.day) first_day,max(x.day) last_day,
    jsonb_agg(public.project_bill_line(p.title,x) order by x.kind desc,x.day,x.at_time nulls last,x.id) lines
    from public.project_entries x where x.workspace_id=w and x.id=any(chosen) and x.supplier is not null and x.bill is null group by x.supplier order by x.supplier loop
   -- the supplier's open draft with work of this project, while a bill has room; one in another currency is not ours to add to
   select d.* into bill from public.purchase_documents d where op='invoice' and d.workspace_id=w and d.supplier_id=work.supplier and d.kind='bill' and d.state='draft'
     and d.currency=(select currency_code from public.workspaces where id=w)
     and exists(select from public.project_entries x where x.workspace_id=w and x.project=p.id and x.bill=d.id)
     and (select count(*) from public.purchase_lines l where l.workspace_id=w and l.purchase_id=d.id)+jsonb_array_length(work.lines)<=200
    order by d.created_datetime desc,d.id limit 1 for update;
   -- saving a bill writes its head and all its lines anew, so what stands is sent again as it is
   kept:=public.save_purchase_draft_v1(w,gen_random_uuid(),bill.revision,case when bill.id is null then '{"kind": "bill"}' else to_jsonb(bill) end
    ||jsonb_build_object('purchase_id',bill.id,'supplier_id',work.supplier,
     'service_from',least(bill.service_from,work.first_day),'service_to',greatest(bill.service_to,work.last_day),
     'lines',coalesce((select jsonb_agg(to_jsonb(l)-case when l.supply is null then 'supply' else '' end order by l.line_no)
       from public.purchase_lines l where l.workspace_id=w and l.purchase_id=bill.id),'[]')||work.lines));
   update public.project_entries x set bill=(kept->>'purchase_id')::uuid where x.workspace_id=w and x.id=any(chosen) and x.supplier=work.supplier and x.bill is null;
   bills:=bills||jsonb_build_array(kept->'purchase_id');
  end loop;
 end if;
 if op='bill' then return '{}'; end if;
 if asked is not null then perform public.command_request_end(w,asked,jsonb_build_object('draft_id',sale->'draft_id','bills',bills)); end if;
 return public.project_draft_answer(w,(sale->>'draft_id')::uuid)||case when buys then jsonb_build_object('bills',bills) else '{}' end;
end $function$;
revoke execute on function public.project_invoice_entries(uuid, text, jsonb, public.freelance_projects, boolean) from public, anon, authenticated;
comment on function public.project_invoice_entries(uuid, text, jsonb, public.freelance_projects, boolean) is
 'Puts work of a project on a draft, one line for each entry, and the partners'' part of it on the bill draft of each supplier. ''invoice'' takes the chosen entries, or the oldest hundred that are ready, and refuses a choice that is not ready all through; ''bill'' takes one entry and makes of its draft and its bill, each its own, what is still missing. For project_work_v1, which checks who asks and holds the project''s row, so that two people never take the same work.';

-- restates 1392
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
  select x.*,s.state,round(q.qty*x.sell*minor)::bigint sale,round(q.qty*x.cost_net*minor)::bigint net_cost,case when s.state='invoiced' then d.issued_invoice_id end issued_invoice_id
   from public.project_entries x
   cross join lateral (select case when x.kind='Time' then round(x.minutes/60.0,6) else coalesce(x.quantity,1) end qty) q
   left join public.project_entry_state(w,p.id) s on s.entry=x.id
   left join public.standalone_invoice_drafts d on d.workspace_id=w and d.id=x.invoice
   where x.workspace_id=w and x.project=p.id
 ), issued as materialized (
  -- voided, replaced or credited whole, it stands no longer: nothing of it was sold
  select i.id,public.invoice_still_due_cents(i.id) due,i.voided_at is null and i.settled_by_invoice_id is null and not exists(select
     from public.invoices c where c.workspace_id=w and c.credit_of_invoice_id=i.id and c.voided_at is null having -sum(c.total_cents)>=i.total_cents) stands
   from public.invoices i where i.workspace_id=w and i.id in (select issued_invoice_id from entry)
 ), sold as (
  select e.sale,case when e.state='ready' then case when e.day>today then 'planned' else 'ready' end
    when e.state='in_review' then 'in_review' when not i.stands then 'void' when i.due>0 then 'invoiced' else 'paid' end state
   from entry e left join issued i on i.id=e.issued_invoice_id where e.state<>'not_billable'
 ), sales as (
  select coalesce(sum(sale) filter (where state='planned'),0) planned,coalesce(sum(sale) filter (where state='ready'),0) ready,
    coalesce(sum(sale) filter (where state='in_review'),0) in_review,coalesce(sum(sale) filter (where state='invoiced'),0) invoiced,
    coalesce(sum(sale) filter (where state='paid'),0) paid,coalesce(sum(sale) filter (where state not in ('planned','void')),0) done,
    nullif(count(*) filter (where state='void'),0) on_void_invoice from sold
 ), costs as (
  select coalesce(sum(net_cost),0) net,count(cost) with_vat from entry where kind in ('Time','Sale','Purchase') and day<=today
 )
 select jsonb_build_object('closed_on',p.closed_on,'hours_planned',p.hours,'minutes_posted',(select coalesce(sum(minutes),0) from entry where kind='Time' and day<=today),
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
 'Where a project stands: the hours up to today, sales by how far they are, what is unpaid, the next event that is not done, the day it was closed and, only for whoever may manage purchases, cost and margin. Amounts are whole minor units before VAT; only unpaid includes it. Unpaid is what the receivables still expect on the invoices the project''s work is on: an invoice that carries lines of something else as well counts whole. Work on an invoice that was voided or credited whole is in no sum and counted apart; one credited in part stays as it is. Work that is not billable is no sale, and its cost counts. The sales count a partner''s work too, also for somebody the list does not show it to. An event without an hour is next for its whole day. For project_work_v1, which checks the right to ask; it writes nothing and takes no lock.';

-- restates 1392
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
 goods jsonb; -- what the issuer of invoices finds missing on a line of this item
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
  when entry and data->>'kind'<>'Sale' and coalesce(data->>'quantity',data->>'unit',data->>'item',data->>'variant') is not null then
   jsonb_build_object('field',(select f from unnest(array['quantity','unit','item','variant']) f where data->>f is not null limit 1),'reason','unexpected')
  when entry and length(trim(data->>'unit'))>20 then '{"field": "unit", "reason": "too_long"}'
  when entry and data->>'item' is null and data->>'variant' is not null then '{"field": "item", "reason": "missing"}'
  -- a category picked from the list replaces the text beside it, so only a typed one is measured
  when not entry and nullif(data->>'category_id','') is null and length(trim(data->>'category'))>60 then '{"field": "category", "reason": "too_long"}'
  when not entry and (data->>'ends')::date<(data->>'starts')::date then '{"field": "ends", "reason": "before_start"}'
  when not entry and data->>'lead' is not null and (data->>'lead')::uuid is distinct from kept.lead and not exists(select from public.members m
    where m.workspace_id=w and m.id=(data->>'lead')::uuid and m.status='active' and not m.is_kiosk) then '{"field": "lead", "reason": "unknown"}'
  when not entry and data->>'supply' not in ('general','property') then '{"field": "supply", "reason": "unknown"}'
  when not entry and data->>'vat_rate_id' is not null and (data->>'vat_rate_id')::uuid is distinct from kept.vat_rate_id and not exists(select
    from public.vat_rates r where r.workspace_id=w and r.id=(data->>'vat_rate_id')::uuid and r.active) then '{"field": "vat_rate_id", "reason": "unknown"}' end;
 if wrong is null and entry and data->>'item' is not null then
  -- the issuer of invoices is asked, so that no sale is filed whose invoice it would refuse; the two countries are the invoice's to judge
  goods:=public.standalone_invoice_goods_input(w,jsonb_build_object('item_id',data->'item','variant_id',data->'variant','unit',jsonb_build_object('code',trim(data->>'unit'))),1,'','','auto')->'missing';
  wrong:=case when goods ? 'line_1_goods_off' then '{"field": "item", "reason": "goods_off"}'
   when goods ? 'line_1_item' then '{"field": "item", "reason": "unknown"}'
   when goods ? 'line_1_variant' then jsonb_build_object('field','variant','reason',case when data->>'variant' is null then 'missing' else 'unknown' end)
   when goods ? 'line_1_unit' then '{"field": "unit", "reason": "unknown"}' end;
 end if;
 foreach field in array case when entry then array['sell','cost','cost_net','minutes','quantity'] else array['hours','budget','cost_budget'] end loop
  exit when wrong is not null;
  amount:=(data->>field)::numeric;
  if field='hours' then amount:=round(amount,2); end if; -- as the column keeps them
  if field='quantity' then digits:=6; end if; -- as a line of an invoice keeps it; it comes last
  if amount<=0 or amount='NaN' then wrong:=jsonb_build_object('field',field,'reason','not_positive');
  elsif amount>(case field when 'minutes' then 525600 when 'hours' then 99999999 when 'quantity' then 999999999999 when 'budget' then 999999999999 when 'cost_budget' then 999999999999 else 9999999999 end) then
   wrong:=jsonb_build_object('field',field,'reason','too_large');
  elsif field not in ('hours','minutes') and scale(trim_scale(amount))>digits then
   wrong:=jsonb_build_object('field',field,'reason','precision','digits',digits);
  end if;
 end loop;
 if wrong is not null then perform public.refuse('DKG11', wrong, (wrong->>'field')||' '||(wrong->>'reason')); end if;
end $function$;
revoke execute on function public.project_fields_check(uuid, text, jsonb) from public, anon, authenticated;
comment on function public.project_fields_check(uuid, text, jsonb) is
 'Refuses a project or an entry that cannot be filed, by the name of the field and the reason: DKG11, with the decimals allowed when a number has too many. The lead and the rate a project already has may stay after they left the lists. Of a worker it says whether one belongs on that kind of entry; project_work_v1 says who may be named. Only a sale has a quantity, a unit and an item; the item, its variant and its unit must be such that an invoice can take them from the stock.';

-- restates 1392: 41 of 176 lines change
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
 zone_name text;
 last_day date;
 state text; -- how far a time or a sale is; other kinds have none
 -- what was sent, and the request it is: an app that lost the answer sends both again. The id of the row alone would not do:
 -- a converted event keeps the id its own 'add' was asked with. A convert names its content too, so somebody who converts
 -- the same event with other values is told that it changed, not that the request is another one.
 content text := md5(data::text);
 asked uuid := case op when 'convert' then md5(op||':'||key_id||':'||content)::uuid else md5(op||':'||key_id)::uuid end;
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
   -- an entry whose line was taken out of its draft names no draft: an app that knows no state offers it again too
   'entries',(select coalesce(jsonb_agg((case when buys then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end)-'invoice_line'||case when s.state is null then '{}'
       when s.state in ('ready','not_billable') then jsonb_build_object('state',s.state,'invoice',null) else jsonb_build_object('state',s.state) end order by day desc,at_time),'[]')
     from public.project_entries b left join public.project_entry_state(w) s on s.entry=b.id where workspace_id=w and (b.supplier is null or buys)));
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
 -- a request that was answered before the project was closed gets its answer again
 if p.closed_on is not null and (op in ('add','convert','invoice','bill') or op='set_billable' and (data->>'billable')::boolean)
   and not exists(select from public.command_request r where r.workspace_id=w and r.request_id=coalesce(asked,(data->>'request_id')::uuid)) then
  perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed');
 end if;
 if op in ('close_project','reopen_project') then
  if (p.closed_on is null)=(op='reopen_project') then return '{"replayed": true}'; end if; -- the first day stays
  if op='close_project' then
   last_day:=coalesce((data->>'day')::date,public.workspace_today(w));
   if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
   perform public.refuse('DKG11', jsonb_build_object('field','project','reason','open_work','ready',o.ready,'in_review',o.in_review), 'work is still to be invoiced')
    from (select count(*) filter (where s.state='ready') ready,count(*) filter (where s.state='in_review') in_review from public.project_entry_state(w,p.id) s) o
    where o.ready+o.in_review>0;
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
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  -- a worker who left may stay on the time their event becomes
  if wid is not null and wid is distinct from e.worker and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
  if data->>'kind' in ('Time','Event') and sid is null and not data ? 'worker' then wid:=coalesce(e.worker,case when not me.is_kiosk then me.id end); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,worker,day,at_time,minutes,sell,cost,cost_net,quantity,unit,item,variant)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric,(data->>'quantity')::numeric,
    -- the unit the price was said for stays, also when the item gets another one
    coalesce(nullif(btrim(data->>'unit'),''),(select i.inventory_unit from public.services i where i.workspace_id=w and i.id=(data->>'item')::uuid)),
    (data->>'item')::uuid,(data->>'variant')::uuid)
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
 if op in ('remove','set_billable') then state:=(select s.state from public.project_entry_state(w,p.id) s where s.entry=e.id); end if;
 if op='set_billable' then
  if state is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_billable_kind"}'::jsonb, 'only time and sales are invoiced'); end if;
  if data->>'billable' is null then perform public.refuse('DKG11', '{"field": "billable", "reason": "missing"}'::jsonb, 'billable or not is required'); end if;
  if e.billable=(data->>'billable')::boolean then return '{"replayed": true}'; end if;
  if state in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the work is on an invoice or its draft'); end if;
  update public.project_entries set billable=not e.billable where id=e.id;
  return '{}';
 end if;
 if op='remove' and e.bill is null and coalesce(state,'ready') in ('ready','not_billable') then
  delete from public.project_entries where id=e.id;
  return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  return public.project_draft_answer(w,e.invoice);
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 return public.project_invoice_entries(w,op,data,p,buys);
end $function$;
revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;
comment on function public.project_work_v1(uuid, text, jsonb) is
 'The one door of the project book: reads it, says where a project stands, and files, changes, invoices, bills and removes projects and entries; an event is assigned to a member, done and opened again; a time or a sale is billable or not; a project is closed when none of its work is open, takes no new work then, and is opened again. The list says of each time and sale how far it is. A request sent again after a lost answer is answered as replayed and changes nothing; a save on an older state of the project or of an event''s worker is refused. A draft states the project''s kind of service and rate on each line. Whom an entry names gets no right by it.';

select public.set_deskilo_schema_version(1394);
