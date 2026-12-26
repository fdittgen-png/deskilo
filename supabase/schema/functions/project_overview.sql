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
end $function$
