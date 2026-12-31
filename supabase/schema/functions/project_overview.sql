-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_overview(w uuid, project uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 money text := (select currency_code from public.workspaces where id=w);
 minor numeric := power(10, public.currency_minor_digits(money));
 today date := public.workspace_today(w);
 buys boolean := public.has_permission(w,'managePurchases');
 sells boolean := public.customer_orders_readable(w); -- not for an assistant, nor without sales orders
 billed boolean := buys and public.feature_effective(w,'purchases') and not public.mcp_is_delegated();
 answer jsonb;
begin
 select * into p from public.freelance_projects where workspace_id=w and id=project_overview.project;
 if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
 with entry as (
  -- an amount is the one its line on a draft comes to: hours to six places times the price, rounded once
  select x.*,s.state,case when x.sell_gross then v.net else round(q.qty*x.sell*minor)::bigint end sale,round(q.qty*x.cost_net*minor)::bigint net_cost,case when s.state='invoiced' then d.issued_invoice_id end issued_invoice_id
   from public.project_entries x
   cross join lateral (select case when x.kind='Time' then round(x.minutes/60.0,6) else coalesce(x.quantity,1) end qty) q
   left join public.project_entry_state(w,p.id) s on s.entry=x.id
   left join public.project_sales_net(w,array(select g from public.project_entries g where g.workspace_id=w and g.project=p.id and g.sell_gross)) v on v.entry=x.id
   left join public.standalone_invoice_drafts d on d.workspace_id=w and d.id=x.invoice
   where x.workspace_id=w and x.project=p.id and x.review is null
 ), ordered as materialized (
  -- the revision in force: an open change leaves it as it was, and a closed rest made one of what was delivered
  select o.id,coalesce(public.kpi_invoice_net(r.frozen#>'{totals,vat_totals}'),(r.frozen#>>'{totals,total_cents}')::bigint) net,
    public.customer_order_revision_currency(r) currency,i.invoice_id
   from public.customer_orders o join public.customer_order_revisions r on r.order_id=o.id and r.status='confirmed' and r.superseded_at is null
    left join public.customer_order_invoicings i on i.order_id=o.id
   where sells and o.workspace_id=w and o.project_id=p.id and o.status in ('confirmed','invoiced')
 ), issued as materialized (
  -- voided, replaced or credited whole, it stands no longer: nothing of it was sold
  select i.id,i.currency,i.id in (select invoice_id from ordered) of_order,coalesce(public.kpi_invoice_net(i.vat_totals),i.total_cents)
     +(select coalesce(sum(coalesce(public.kpi_invoice_net(c.vat_totals),c.total_cents)),0) from public.invoices c
       where c.workspace_id=w and c.credit_of_invoice_id=i.id and c.voided_at is null) net,
    case when i.settled_by_invoice_id is null then (select b.to_collect+b.given_up from public.invoice_balance(i.id) b)
     else (select b.open+b.given_up from public.invoice_standing(i.id) b) end due,i.voided_at is null and not exists(select
     from public.invoices c where c.workspace_id=w and c.credit_of_invoice_id=i.id and c.voided_at is null having -sum(c.total_cents)>=i.total_cents) stands
   from public.invoices i where i.workspace_id=w and i.id in (select issued_invoice_id from entry union select invoice_id from ordered)
 ), orders as (
  select coalesce(sum(net) filter (where what='ordered'),0) ordered,coalesce(sum(net) filter (where what in ('open','paid')),0) invoiced,
    coalesce(sum(net) filter (where what='paid'),0) paid,count(*)>0 some
   from (select 'ordered' what,net from ordered where currency=money
    union all select case when not stands then 'void' when due>0 then 'open' else 'paid' end,net from issued where of_order and currency=money) x
 ), bill as materialized (
  -- the bills of the project's purchase orders, less their credit notes; one that an entry names is in the cost of that entry
  select n.with_vat,case when d.currency=money then n.net else public.money_at_rate(n.net,d.currency,money,(select x.rate from public.document_exchange_rates x
      where x.workspace_id=w and x.document_kind='purchase' and x.document_id=d.id and x.currency=d.currency and x.functional_currency=money)) end net
   from public.purchase_orders o join public.purchase_documents d on d.workspace_id=w and d.purchase_order_id=o.id and d.kind='bill' and d.state in ('approved','pending')
    cross join lateral (select public.purchase_billed_net_cents(d.id)-coalesce(sum(case when b.id=d.id then l.gross_cents else -l.gross_cents end),0)::bigint net,count(l.id) with_vat
     -- a line that does not say its amount before VAT stands in no sum
     from public.purchase_documents b join public.purchase_lines l on l.purchase_id=b.id and l.net_cents is null
     where b.id=d.id or (b.original_document_id=d.id and b.kind='credit_note' and b.state='approved')) n
   where billed and o.workspace_id=w and o.project_id=p.id
    and not exists(select from public.project_entries x where x.workspace_id=w and x.bill=d.id)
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
  select e.net+b.net net,e.with_vat+b.with_vat with_vat
   from (select coalesce(sum(net_cost),0) net,count(cost) with_vat from entry where kind in ('Time','Sale','Purchase') and day<=today) e,
    (select coalesce(sum(net),0) net,coalesce(sum(with_vat),0) with_vat from bill where net is not null) b
 )
 select jsonb_build_object('closed_on',p.closed_on,'hours_planned',p.hours,'minutes_posted',(select coalesce(sum(minutes),0) from entry where kind='Time' and day<=today),
   'sales_budget',round(p.budget*minor),'budget_state',case when s.done>p.budget*minor then 'over' when p.budget is not null then 'within' end,
   'sales',jsonb_build_object('planned',s.planned,'ready',s.ready,'in_review',s.in_review,'invoiced',s.invoiced,'paid',s.paid),
   'on_void_invoice',s.on_void_invoice,'unpaid',(select coalesce(sum(due),0) from issued where stands and currency=money),
   'orders',case when o.some then jsonb_build_object('ordered',o.ordered,'invoiced',o.invoiced,'paid',o.paid) end,
   -- without a rate there is no honest sum: such a document is left out, and said
   'in_other_currency',nullif((select count(*) from ordered where currency<>money)+(select count(*) from issued where stands and currency<>money)
     +(select count(*) from bill where net is null),0),
   -- an event without an hour is a task of its whole day, and stands before the hours of that day
   'next',(select jsonb_build_object('id',id,'label',label,'day',day,'at_time',at_time,'minutes',minutes,'worker',worker)
     from entry where kind='Event' and done_on is null and case when at_time is null then day>=today else at_time>=(select public.business_now(w)) end
     order by day,at_time nulls first,id limit 1))
  ||case when buys then jsonb_build_object('cost_budget',round(p.cost_budget*minor),'cost',c.net,'costs_with_vat',c.with_vat,
   'margin',case when c.with_vat=0 then s.done+o.invoiced-c.net end,
   'cost_state',case when c.net>p.cost_budget*minor then 'over' when p.cost_budget is not null then 'within' end) else '{}' end
  into answer from sales s,costs c,orders o;
 return jsonb_strip_nulls(answer||public.project_milestone_figures(w,p.id)); -- what nobody planned, and a margin that would be wrong, have no key
end $function$
