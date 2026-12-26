-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_documents(w uuid, project uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 zone_name text := (select coalesce(nullif(timezone,''),'UTC') from public.workspaces where id=w);
 sells boolean := public.customer_orders_readable(w);
 billed boolean := public.has_permission(w,'managePurchases') and public.feature_effective(w,'purchases') and not public.mcp_is_delegated();
 buys boolean := billed and public.feature_effective(w,'purchaseOrders');
 answer jsonb;
begin
 select * into p from public.freelance_projects where workspace_id=w and id=project_documents.project;
 if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
 with sold as materialized (
  select o.id,o.reference,o.status,o.created_datetime,r.ordered_on,public.customer_order_revision_currency(r) currency,i.invoice_id,
    -- a draft has no amount yet: a confirmation works it out
    case when r.status='confirmed' then coalesce(public.kpi_invoice_net(r.frozen#>'{totals,vat_totals}'),(r.frozen#>>'{totals,total_cents}')::bigint) end net
   from public.customer_orders o
    -- the revision in force, and of an order that never had one its draft
    join lateral (select x.* from public.customer_order_revisions x where x.order_id=o.id and x.superseded_at is null
     order by x.status='confirmed' desc,x.revision desc limit 1) r on true
    left join public.customer_order_invoicings i on i.order_id=o.id
   where sells and o.workspace_id=w and o.project_id=p.id
 ), issued as materialized (
  select i.*,s.id order_id from public.invoices i left join sold s on s.invoice_id=i.id
   where i.workspace_id=w and (s.id is not null or i.id in (select d.issued_invoice_id from public.project_entry_state(w,p.id) e
     join public.project_entries x on x.workspace_id=w and x.id=e.entry join public.standalone_invoice_drafts d on d.workspace_id=w and d.id=x.invoice where e.state='invoiced'))
 ), document as (
  -- step: of two documents of one moment the one that follows stands first
  select 'order' as kind,id,reference as number,ordered_on as day,net,currency,status as state,null::uuid as of,created_datetime as made,1 as step from sold
  union all
  -- the words of customer_order_payment, for an invoice of the work too
  select 'invoice',i.id,i.number,(i.issued_at at time zone zone_name)::date,coalesce(public.kpi_invoice_net(i.vat_totals),i.total_cents),i.currency,
    case when i.voided_at is not null then 'void' when c.credited>0 and i.total_cents<=c.credited then 'credited' when i.total_cents<=c.credited then 'paid'
     when m.status='confirmed' and (m.resolution<>'under_accepted' or m.writeoff_at is not null or m.paid_cents>=i.total_cents-c.credited) then 'paid'
     when m.status='confirmed' and m.paid_cents>0 then 'partly' else 'unpaid' end,i.order_id,i.created_datetime,2
   from issued i left join public.invoice_matches m on m.invoice_id=i.id
    cross join lateral (select coalesce(-sum(n.total_cents),0) credited from public.invoices n where n.workspace_id=w and n.credit_of_invoice_id=i.id and n.voided_at is null) c
  union all
  select 'credit_note',n.id,n.number,(n.issued_at at time zone zone_name)::date,coalesce(public.kpi_invoice_net(n.vat_totals),n.total_cents),n.currency,
    case when n.voided_at is not null then 'void' end,i.id,n.created_datetime,3
   from issued i join public.invoices n on n.workspace_id=w and n.credit_of_invoice_id=i.id
  union all
  -- the number the supplier was sent; before it left, the order's own
  select 'purchase_order',o.id,coalesce(o.document_number,o.reference),(coalesce(o.sent_at,o.created_datetime) at time zone zone_name)::date,
    case when o.closed_at is not null then public.purchase_order_expected_cents(o.id)
     else (select sum(round(l.quantity*l.unit_price_cents))::bigint from public.purchase_order_lines l where l.order_id=o.id) end,o.currency,o.state,null,o.created_datetime,1
   from public.purchase_orders o where buys and o.workspace_id=w and o.project_id=p.id
  union all
  select 'bill',d.id,nullif(btrim(d.original_reference),''),coalesce(d.original_date,d.received_on,(d.created_datetime at time zone zone_name)::date),
    -- known only where every line says its amount before VAT
    (select case when count(*)=count(l.net_cents) then sum(l.net_cents) end::bigint from public.purchase_lines l where l.purchase_id=d.id),d.currency,d.state,
    case when buys then d.purchase_order_id end,d.created_datetime,2
   from public.purchase_documents d where billed and d.workspace_id=w and d.kind='bill'
    and (d.purchase_order_id in (select o.id from public.purchase_orders o where o.workspace_id=w and o.project_id=p.id)
     or d.id in (select x.bill from public.project_entries x where x.workspace_id=w and x.project=p.id))
 ), placed as (
  select x.*,row_number() over (order by day desc,made desc,step desc,id) place from document x
 )
 select jsonb_build_object('documents',coalesce(jsonb_agg(jsonb_build_object('kind',kind,'id',id,'number',number,'day',day,'net',net,'currency',currency,
   'state',state,'of',of) order by place) filter (where place<=200),'[]'),'rest',nullif(greatest(count(*)-200,0),0)) into answer from placed;
 return jsonb_strip_nulls(answer); -- what a document does not have, has no key
end $function$
