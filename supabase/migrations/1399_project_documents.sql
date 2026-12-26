-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new column that may be empty and new keys in answers; an app of the last release saves a purchase order without a word on the project, and it stays)
-- audience: all row readers (the id of the project stands in the row of a purchase order; its name only with the project book)
--
-- What belongs to a project stands on its page, each document once.
--
--   * A purchase order may name a project of the business (project_id). Whoever reads the project book says so; a closed project
--     takes no new order. A supplier's bill follows its purchase order and needs no word of its own.
--   * 'documents' lists the customer's orders and their invoices, the invoices of the work, their credit notes, the purchase
--     orders and the bills. It adds nothing up.
--   * The overview takes the orders and those bills into its own figures: ordered, invoiced, paid; unpaid; cost; margin. An
--     order's invoice is never work, and a bill that an entry names is in the cost of that entry already.
--   * Who may not manage purchases gets no key about them, neither a purchase order nor a bill nor a cost.
--   * A document in another currency without a rate is in no sum; the overview says how many there are.
--   * save_purchase_order_v1 is stated whole again: what it refused with a general code and a sentence it refuses with a code, a
--     field and a reason, in the same sentence. The app showed the general notice for the one and shows it for the other.

alter table public.purchase_orders
  add column project_id uuid,
  add constraint purchase_orders_project_fkey foreign key (workspace_id, project_id)
    references public.freelance_projects (workspace_id, id) on delete restrict;
create index purchase_orders_project_idx on public.purchase_orders (workspace_id, project_id) where project_id is not null;
create index customer_orders_project_idx on public.customer_orders (workspace_id, project_id) where project_id is not null;
comment on column public.purchase_orders.project_id is 'The project this is bought for; empty for the business itself. The bills of the order follow it.';

create function public.project_documents(w uuid, project uuid)
 returns jsonb
 language plpgsql stable
 set search_path to 'public'
as $function$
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
end $function$;
revoke execute on function public.project_documents(uuid, uuid) from public, anon, authenticated;
comment on function public.project_documents(uuid, uuid) is
 'The documents of a project, each once and newest first, at most 200 (rest: how many there are besides): the customer''s orders, the invoice of each, the issued invoices of its work, their credit notes, the purchase orders and the bills that follow them or were made from its entries. Each with number, day, amount before VAT in its own currency, state and the document it follows. No purchase without the right to manage purchases. It adds nothing up: the overview does.';

-- restates 1398: 42 of 89 lines change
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
  select x.*,s.state,round(q.qty*x.sell*minor)::bigint sale,round(q.qty*x.cost_net*minor)::bigint net_cost,case when s.state='invoiced' then d.issued_invoice_id end issued_invoice_id
   from public.project_entries x
   cross join lateral (select case when x.kind='Time' then round(x.minutes/60.0,6) else coalesce(x.quantity,1) end qty) q
   left join public.project_entry_state(w,p.id) s on s.entry=x.id
   left join public.standalone_invoice_drafts d on d.workspace_id=w and d.id=x.invoice
   where x.workspace_id=w and x.project=p.id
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
    public.invoice_still_due_cents(i.id) due,i.voided_at is null and i.settled_by_invoice_id is null and not exists(select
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
     from entry where kind='Event' and done_on is null and case when at_time is null then day>=today else at_time>=now() end
     order by day,at_time nulls first,id limit 1))
  ||case when buys then jsonb_build_object('cost_budget',round(p.cost_budget*minor),'cost',c.net,'costs_with_vat',c.with_vat,
   'margin',case when c.with_vat=0 then s.done+o.invoiced-c.net end,
   'cost_state',case when c.net>p.cost_budget*minor then 'over' when p.cost_budget is not null then 'within' end) else '{}' end
  into answer from sales s,costs c,orders o;
 return jsonb_strip_nulls(answer); -- what nobody planned, and a margin that would be wrong, have no key
end $function$;
revoke execute on function public.project_overview(uuid, uuid) from public, anon, authenticated;
comment on function public.project_overview(uuid, uuid) is
 'Where a project stands, in the money of the business: hours, the sales of its work by how far they are, the customer''s orders (ordered, invoiced, paid), what is unpaid, the next event and, for who manages purchases, cost and margin. Cost is that of the entries and of the bills that follow the project''s purchase orders and that no entry names. A document in another currency without a rate is in no sum and counted in in_other_currency.';

-- restates 1338
CREATE OR REPLACE FUNCTION public.purchase_order_json(p_order uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', o.id, 'reference', o.reference, 'year', o.year, 'number', o.number, 'document_number', o.document_number,
    'supplier_id', o.supplier_id, 'supplier_name', s.name, 'state', o.state,
    'currency', o.currency, 'expected_on', o.expected_on, 'note', o.note,
    'recipient_email', o.recipient_email, 'revision', o.revision,
    'sent_at', o.sent_at, 'sent_via', o.sent_via, 'cancelled_at', o.cancelled_at,
    'cancel_reason', o.cancel_reason,
    'closed_at', o.closed_at, 'close_reason', o.close_reason, 'created_at', o.created_datetime,
    'accepted_cents', public.purchase_order_expected_cents(o.id),
    'lines', coalesce((select jsonb_agg(jsonb_build_object(
               'line_no', l.line_no, 'service_id', l.service_id, 'description', l.description,
               'quantity', l.quantity, 'unit', l.unit, 'unit_price_cents', l.unit_price_cents,
               'vat_rate_percent', l.vat_rate_percent, 'received_quantity', l.received_quantity,
               'rejected_quantity', l.rejected_quantity)
             order by l.line_no) from public.purchase_order_lines l where l.order_id = o.id), '[]'::jsonb),
    'project_id', o.project_id)
    -- the name of the project only for who reads the project book
    || coalesce((select jsonb_build_object('project_title', (select p.title from public.freelance_projects p
                                                              where p.workspace_id = o.workspace_id and p.id = o.project_id))
                   from public.members m
                  where m.workspace_id = o.workspace_id and m.user_id = auth.uid() and public.project_book_readable_by(m.id)), '{}'::jsonb)
    from public.purchase_orders o join public.suppliers s on s.id = o.supplier_id
   where o.id = p_order;
$function$;
revoke execute on function public.purchase_order_json(uuid) from public, anon, authenticated;

-- restates 0681: 15 of 157 lines change
CREATE OR REPLACE FUNCTION public.save_purchase_order_v1(p_workspace_id uuid, p_request_id uuid, p_expected_revision integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_order public.purchase_orders;
  v_id uuid := nullif(p_payload ->> 'order_id', '')::uuid;
  v_supplier uuid := nullif(p_payload ->> 'supplier_id', '')::uuid;
  v_currency text;
  v_tz text;
  v_year int;
  v_number int;
  v_email text := btrim(coalesce(p_payload ->> 'recipient_email', ''));
  e jsonb;
  n int := 0;
  v_item uuid;
  v_desc text;
  v_qty numeric;
  v_price bigint;
  v_rate numeric;
  v_rate_id uuid;
  v_project uuid := nullif(p_payload ->> 'project_id', '')::uuid;
  v_closed date;
begin
  v_me := public.purchase_order_actor(p_workspace_id);
  if p_request_id is null or p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    perform public.refuse('DKG11', '{"field": "request_id", "reason": "missing"}'::jsonb, 'an order and a request id are required');
  end if;
  v_digest := md5(p_payload::text || coalesce(p_expected_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_save', v_digest);
  if v_done is not null then return v_done; end if;

  if v_supplier is null or not exists (
       select 1 from public.suppliers s
        where s.id = v_supplier and s.workspace_id = p_workspace_id and s.status = 'active') then
    perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "unknown"}'::jsonb, 'an order goes to an active supplier of the space');
  end if;
  select upper(w.currency_code), coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  v_currency := upper(coalesce(nullif(btrim(p_payload ->> 'currency'), ''), v_currency));
  if v_currency !~ '^[A-Z]{3}$' then
    perform public.refuse('DKG11', '{"field": "currency", "reason": "unknown"}'::jsonb, 'unknown currency');
  end if;
  if v_email <> '' and (v_email !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$' or v_email ~ '[\r\n]') then
    perform public.refuse('DKG11', '{"field": "recipient_email", "reason": "invalid"}'::jsonb, 'the address the order is e-mailed to is not an e-mail address');
  end if;
  if coalesce(jsonb_typeof(p_payload -> 'lines'), '') <> 'array'
     or jsonb_array_length(p_payload -> 'lines') not between 1 and 200 then
    perform public.refuse('DKG11', '{"field": "lines", "reason": "count"}'::jsonb, 'an order has between 1 and 200 lines');
  end if;

  if v_id is null then
    if coalesce(p_expected_revision, 0) <> 0 then
      raise exception 'a new order has no revision yet' using errcode = '40001';
    end if;
    v_year := extract(year from (now() at time zone v_tz))::int;
    insert into public.purchase_order_counters (workspace_id, year, last_number)
    values (p_workspace_id, v_year, 1)
    on conflict (workspace_id, year) do update
      set last_number = public.purchase_order_counters.last_number + 1
    returning last_number into v_number;
    insert into public.purchase_orders
      (workspace_id, year, number, supplier_id, currency, expected_on, note, recipient_email,
       created_by_member_id)
    values (p_workspace_id, v_year, v_number, v_supplier, v_currency,
            nullif(p_payload ->> 'expected_on', '')::date,
            left(coalesce(p_payload ->> 'note', ''), 1000), v_email, v_me)
    returning * into v_order;
  else
    select * into v_order from public.purchase_orders
     where id = v_id and workspace_id = p_workspace_id for update;
    if v_order.id is null then perform public.refuse('DKG11', '{"field": "order_id", "reason": "unknown"}'::jsonb, 'unknown purchase order'); end if;
    if v_order.state <> 'draft' then
      perform public.refuse('DKG32', jsonb_build_object('reason', 'not_draft', 'state', v_order.state), 'only a draft purchase order is edited');
    end if;
    if v_order.revision <> coalesce(p_expected_revision, -1) then
      raise exception 'stale revision' using errcode = '40001';
    end if;
    perform public.purchase_order_no_send_in_flight(v_order.id);
    update public.purchase_orders set
        revision = revision + 1, supplier_id = v_supplier, currency = v_currency,
        expected_on = nullif(p_payload ->> 'expected_on', '')::date,
        note = left(coalesce(p_payload ->> 'note', ''), 1000), recipient_email = v_email
      where id = v_order.id
      returning * into v_order;
    delete from public.purchase_order_lines where order_id = v_order.id;
  end if;

  -- an app of before does not send the key: the order keeps its project
  if p_payload ? 'project_id' and v_project is distinct from v_order.project_id then
    if not public.project_book_readable_by(v_me) then
      perform public.refuse('DKN01', '{"field": "project_id", "reason": "project_book"}'::jsonb, 'the project book is required');
    end if;
    if v_project is not null then
      select p.closed_on into v_closed from public.freelance_projects p where p.workspace_id = p_workspace_id and p.id = v_project;
      if not found then perform public.refuse('DKG11', '{"field": "project_id", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
      if v_closed is not null then perform public.refuse('DKG11', '{"field": "project_id", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
    end if;
    update public.purchase_orders set project_id = v_project where id = v_order.id;
  end if;

  for e in select value from jsonb_array_elements(p_payload -> 'lines') loop
    n := n + 1;
    v_item := nullif(e ->> 'service_id', '')::uuid;
    if v_item is not null and not exists (
         select 1 from public.services s where s.id = v_item and s.workspace_id = p_workspace_id) then
      perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].service_id', n - 1), 'reason', 'unknown'), 'unknown item');
    end if;
    v_desc := btrim(coalesce(e ->> 'description', ''));
    if v_desc = '' and v_item is not null then
      select s.name into v_desc from public.services s where s.id = v_item;
    end if;
    if v_desc = '' then
      perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].description', n - 1), 'reason', 'missing'), 'a line names an item or describes what is ordered');
    end if;
    v_qty := nullif(e ->> 'quantity', '')::numeric;
    if v_qty is null or v_qty <= 0 then
      perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].quantity', n - 1), 'reason', 'invalid'), 'a line is ordered in a quantity above zero');
    end if;
    v_price := nullif(e ->> 'unit_price_cents', '')::bigint;
    if v_price is null or v_price < 0 then
      perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].unit_price_cents', n - 1), 'reason', 'missing'), 'a line has a unit price');
    end if;
    v_rate := nullif(e ->> 'vat_rate_percent', '')::numeric;
    v_rate_id := nullif(e ->> 'vat_rate_id', '')::uuid;
    if v_rate_id is not null then
      select r.percent into v_rate from public.vat_rates r
       where r.id = v_rate_id and r.workspace_id = p_workspace_id and r.active;
      if not found then
        perform public.stock_config_refuse(format('lines[%s].vat_rate_id', n - 1), 'vat_rate_unknown');
      end if;
    end if;
    if not public.unit_is_pickable(p_workspace_id, e ->> 'unit', v_item) then
      perform public.stock_config_refuse(format('lines[%s].unit', n - 1), 'unit_unknown');
    end if;
    if not public.unit_is_convertible(p_workspace_id, v_item, e ->> 'unit') then
      perform public.stock_config_refuse(format('lines[%s].unit', n - 1), 'unit_unmapped');
    end if;
    if not public.vat_percent_is_known(p_workspace_id, v_rate) then
      perform public.stock_config_refuse(format('lines[%s].vat_rate_percent', n - 1), 'vat_rate_unknown');
    end if;
    insert into public.purchase_order_lines
      (workspace_id, order_id, line_no, service_id, description, quantity, unit,
       unit_price_cents, vat_rate_percent, vat_rate_id)
    values (p_workspace_id, v_order.id, n, v_item, left(v_desc, 500), v_qty,
            left(btrim(coalesce(e ->> 'unit', '')), 20), v_price, v_rate, v_rate_id);
  end loop;

  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_save', v_digest,
                                     public.purchase_order_json(v_order.id));
end;
$function$;
revoke execute on function public.save_purchase_order_v1(uuid, uuid, integer, jsonb) from public, anon;

-- restates 1398: 2 of 178 lines change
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
 elsif op='documents' then -- not for an assistant, who reads none of these documents elsewhere: command_actor refused them above
  return public.project_documents(w,(data->>'project')::uuid);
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
 'The one door of the project book: reads it, says where a project stands and which documents belong to it, and files, changes, invoices, bills and removes projects and entries; an event is assigned to a member, done and opened again; a time or a sale is billable or not; a project is closed when none of its work is open, takes no new work then, and is opened again. The list says of each time and sale how far it is. A request sent again after a lost answer is answered as replayed and changes nothing; a save on an older state of the project or of an event''s worker is refused. A draft states the project''s kind of service and rate on each line. Whom an entry names gets no right by it.';

select public.set_deskilo_schema_version(1399);
