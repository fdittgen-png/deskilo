-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new columns, two new functions and new keys in the answers. An app of the last release shows a closed purchase
--  order as partly received, and a delivery or a cancelling it sends for it is refused; a closed sales order it shows
--  with the quantities that were delivered)
--
-- The rest of an order that never comes, or is no longer wanted, is closed with a reason, buying and selling.
--
-- A purchase order keeps its lines, what was ordered and what was received, and its state partly_received. Its mark
-- closed_at says that no more is expected, so stock_outlook counts nothing of it as on its way.
--   * After closing nothing more is received: a delivery is refused (DKG32, closed), as is cancelling. Goods that come
--     after all are ordered anew, so that no stock arrives on an order everybody reads as finished.
--   * Goods of a received delivery that are corrected or sent back move the stock, never the order: received stays what
--     arrived, and the closed rest does not open again.
--
-- A sales order gets a last confirmed revision that holds what was delivered: the goods lines at their delivered
-- quantity, a goods line of which nothing left dropped, every other line as it was, all at the prices of the order.
-- What is left to deliver, the backlog, the late orders, the promised stock, the payments in advance and the invoice
-- all read the revision in force, so they agree without a rule of their own. The revision before it keeps what was
-- ordered. The closed order is not amended again.
--   * Money paid in advance above the new total refuses the closing (DKQ16, advance): the difference is paid back
--     first. What was paid up to the total stays with the order and pays its invoice.
--   * An order that has its invoice keeps its rest (DKQ16, invoiced): the invoice holds the whole order.

-- audience: all row readers (whoever reads the order reads that its rest was closed, and why)
alter table public.purchase_orders
  add column closed_at timestamptz,
  add column close_reason text not null default '' check (char_length(close_reason) <= 300),
  add constraint purchase_orders_closed_rest check (
    (closed_at is null and close_reason = '') or (closed_at is not null and close_reason <> '' and state = 'partly_received'));

comment on column public.purchase_orders.closed_at is
  'when the rest of a partly received order was closed: nothing more is expected and nothing more is received';

-- audience: all row readers (whoever reads the order reads that its rest was closed, and why)
alter table public.customer_orders
  add column closed_at timestamptz,
  add column close_reason text not null default '' check (char_length(close_reason) <= 500),
  add column closed_by_member_id uuid,
  add column closed_revision int,
  add column close_request_id uuid,
  add column closed_ordered numeric,
  add column closed_delivered numeric,
  add constraint customer_orders_closed_rest check (
    (closed_at is null) = (closed_revision is null) and (closed_at is null) = (close_request_id is null)
    and (closed_at is null) = (close_reason = ''));
comment on column public.customer_orders.closed_revision is
  'the revision that holds what was delivered when the rest was closed; the one before it keeps what was ordered';
comment on column public.customer_orders.closed_ordered is
  'the goods ordered when the rest was closed; empty when they are counted in several units';

-- a closed rest is final: no delivery, no cancelling and no edit after it
create function public.purchase_orders_rest_final()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  raise exception 'the rest of this purchase order is closed' using errcode = 'DKG32', detail = '{"reason": "closed"}';
end;
$function$;
revoke execute on function public.purchase_orders_rest_final() from public, anon, authenticated;
create trigger purchase_orders_rest_final before update on public.purchase_orders
  for each row when (old.closed_at is not null) execute function public.purchase_orders_rest_final();

-- restates 1198: the two fields of the closing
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
             order by l.line_no) from public.purchase_order_lines l where l.order_id = o.id), '[]'::jsonb))
    from public.purchase_orders o join public.suppliers s on s.id = o.supplier_id
   where o.id = p_order;
$function$;
revoke execute on function public.purchase_order_json(uuid) from public, anon;

-- restates 1272: a closed order is not on its way
CREATE OR REPLACE FUNCTION public.stock_outlook(p_workspace_id uuid)
 RETURNS TABLE(item_id uuid, on_order numeric, in_drafts numeric, promised numeric, unread integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with open_line as (
    select l.service_id as item_id, nullif(btrim(l.unit), '') as unit,
           l.quantity - l.received_quantity - l.rejected_quantity as quantity,
           case when o.state = 'draft' then 'draft' else 'order' end as kind
      from public.purchase_orders o
      join public.purchase_order_lines l on l.order_id = o.id
     where o.workspace_id = p_workspace_id and o.state in ('draft', 'sent', 'partly_received')
       and o.closed_at is null
       and l.service_id is not null
    union all
    select g.item_id, g.unit, g.quantity_left, 'promise'
      from public.customer_orders o
     cross join lateral public.order_goods_left(o.id) g
     where o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced') and o.order_type <> 'return'
       and g.item_id is not null
  ), counted as (
    -- six decimals, as the stock ledger keeps a quantity
    select s.id as item_id, w.kind, f.num is null as unknown,
           trim_scale(round(w.quantity * f.num / f.den, 6)) as quantity
      from open_line w
      join public.services s on s.id = w.item_id and s.workspace_id = p_workspace_id
      left join lateral public.unit_factor(p_workspace_id, s.id, w.unit, s.inventory_unit) f on true
     where w.quantity > 0
  )
  select c.item_id,
         coalesce(sum(c.quantity) filter (where c.kind = 'order'), 0),
         coalesce(sum(c.quantity) filter (where c.kind = 'draft'), 0),
         coalesce(sum(c.quantity) filter (where c.kind = 'promise'), 0),
         (count(*) filter (where c.unknown))::integer
    from counted c
   group by c.item_id;
$function$;
revoke execute on function public.stock_outlook(uuid) from public, anon;

create function public.close_purchase_order_rest_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text := md5(p_order_id::text || coalesce(p_revision, 0)::text || v_reason);
  v_done jsonb;
  v_order public.purchase_orders;
begin
  perform public.purchase_order_actor(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKG32', '{"reason": "no_request"}', 'a request id is required');
  end if;
  if v_reason = '' or char_length(v_reason) > 300 then
    perform public.refuse('DKG32', '{"reason": "no_reason"}', 'a closed rest says why, in at most 300 characters');
  end if;
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_close', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_order from public.purchase_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_order.id is null then
    perform public.refuse('DKG32', '{"reason": "unknown"}', 'unknown purchase order');
  end if;
  if v_order.closed_at is not null then
    perform public.refuse('DKG32', '{"reason": "closed"}', 'the rest of this purchase order is closed');
  end if;
  if v_order.state = 'received' then
    perform public.refuse('DKG32', '{"reason": "nothing_left"}', 'everything arrived: there is no rest to close');
  end if;
  if v_order.state = 'cancelled' then
    perform public.refuse('DKG32', '{"reason": "cancelled"}', 'a cancelled purchase order has no rest');
  end if;
  -- rejected goods did not arrive: an order of which nothing was kept is cancelled
  if v_order.state <> 'partly_received' or not exists (
       select 1 from public.purchase_order_lines l where l.order_id = v_order.id and l.received_quantity > 0) then
    perform public.refuse('DKG32', '{"reason": "nothing_received"}', 'nothing arrived yet: cancel the order');
  end if;
  if v_order.revision <> coalesce(p_revision, -1) then
    raise exception 'stale revision' using errcode = '40001';
  end if;
  perform public.purchase_order_no_send_in_flight(v_order.id);
  update public.purchase_orders
     set closed_at = now(), close_reason = v_reason, revision = revision + 1
   where id = v_order.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_close', v_digest,
                                     public.purchase_order_json(v_order.id));
end;
$function$;
revoke execute on function public.close_purchase_order_rest_v1(uuid, uuid, integer, text, uuid) from public, anon;
grant execute on function public.close_purchase_order_rest_v1(uuid, uuid, integer, text, uuid) to authenticated;

-- restates 1283: the field closed
CREATE OR REPLACE FUNCTION public.customer_order_json(o customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    -- what kind the order is, and the order or the project it names
    'order_type', o.order_type,
    'returns_order_id', o.returns_order_id,
    'returns_order_reference', (select r.reference from public.customer_orders r where r.id = o.returns_order_id),
    'project_id', o.project_id,
    'project_title', (select p.title from public.freelance_projects p
                       where p.workspace_id = o.workspace_id and p.id = o.project_id),
    'origin_quote_reference', (select q.reference from public.customer_quotes q where q.id = o.origin_quote_id),
    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    -- the closed rest: when, why, by which revision, and what was ordered and delivered (both empty over several units)
    'closed', case when o.closed_at is not null then jsonb_build_object(
      'at', o.closed_at, 'reason', o.close_reason, 'revision', o.closed_revision,
      'ordered', trim_scale(o.closed_ordered)::text, 'delivered', trim_scale(o.closed_delivered)::text) end,
    -- a confirmed order whose amendment is open: the confirmed revision still holds, the change waits
    'has_open_change', o.status = 'confirmed' and exists (
      select 1 from public.customer_order_revisions d where d.order_id = o.id and d.status = 'draft'),
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        -- the goods go to another country than the customer's, while the VAT stays the customer's
        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
        'currency', public.customer_order_revision_currency(r),
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        -- each line's number by its identity (a confirmed revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line came from: its quote and the quote's own line, whatever the order's number
        'line_origins', public.customer_order_line_origins(o, r.lines),
        -- each line's day wanted and ship day, and where each comes from
        'line_dates', public.customer_order_line_dates(o, r),
        -- where each line's price comes from, its list price and the percentage taken off it
        'line_prices', public.document_line_prices(r.lines),
        -- the address of each line that says its own
        'line_addresses', public.document_line_addresses(r.lines),
        -- the draft's lines whose price the customer accepted, which no save works out again
        'accepted_lines', case when r.status = 'draft'
          then public.document_lines_accepted(o.workspace_id, r.lines, o.returns_order_id::text, o.id,
                                              public.customer_order_revision_currency(r)) else '[]'::jsonb end,
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb),
    'invoicing', (select jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number, 'invoiced_at', i.invoiced_at)
      from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = o.id),
    -- the payment of the order's invoice, read from it: none while there is no invoice
    'payment', public.customer_order_payment(o),
    -- the seller's ship day, moved without a revision, at the version a change names
    'ship_confirmed_on', (select s.ship_confirmed_on from public.customer_order_ship_dates s
                           where s.order_id = o.id and s.line_id = ''),
    'ship_dates_version', o.ship_dates_version,
    'late', public.customer_order_late(o),
    -- what is delivered and left, per line, and whether a part of it may leave
    'delivery', public.customer_order_delivery(o),
    'goods_to_deliver', o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.order_goods_left(o.id) g where g.quantity_left > 0));
$function$;
revoke execute on function public.customer_order_json(public.customer_orders) from public, anon;

-- restates 1293: the event closed
CREATE OR REPLACE FUNCTION public.customer_order_events(o customer_orders)
 RETURNS TABLE(kind text, at timestamp with time zone, rank integer, id uuid, member_id uuid, revision integer, reason text, delivery_id uuid, invoice_id uuid, invoice_number text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  -- the creation and an amendment are stamped with the account that wrote the row: its member here
  select 'created', o.created_datetime, 0, o.id,
         (select m.id from public.members m
           where m.workspace_id = o.workspace_id and m.user_id = o.created_by_user limit 1),
         1, null::text, null::uuid, null::uuid, null::text
  union all
  select 'amended', r.created_datetime, 2 * r.revision - 1, r.id,
         (select m.id from public.members m
           where m.workspace_id = o.workspace_id and m.user_id = r.created_by_user limit 1),
         r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.revision > 1
     -- the revision a closed rest wrote is told as the closing
     and r.revision is distinct from o.closed_revision
  union all
  select 'confirmed', r.confirmed_at, 2 * r.revision, r.id, r.confirmed_by_member_id, r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.status = 'confirmed'
     and r.revision is distinct from o.closed_revision
  union all
  select 'delivered', d.delivered_at, 1000000, d.id, d.delivered_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id
  union all
  -- the newest word on who carries a delivery and its code
  select 'tracked', d.tracked_at, 1000001, d.id, d.tracked_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id and d.tracked_at is not null
  union all
  select 'invoiced', i.invoiced_at, 2000000, i.invoice_id, i.invoiced_by_member_id, null, null, null, i.invoice_id, v.number
    from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id
   where i.order_id = o.id
  union all
  select 'closed', o.closed_at, 1500000, o.id, o.closed_by_member_id, o.closed_revision, o.close_reason, null, null, null
   where o.closed_at is not null
  union all
  select 'cancelled', o.cancelled_at, 3000000, o.id, o.cancelled_by_member_id, null, o.cancel_reason, null, null, null
   where o.cancelled_at is not null;
$function$;
revoke execute on function public.customer_order_events(public.customer_orders) from public, anon;

-- restates 1122: a closed order is not amended
CREATE OR REPLACE FUNCTION public.amend_customer_order_v1(p_workspace_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_last public.customer_order_revisions;
  v_new public.customer_order_revisions;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order is amended' using errcode = 'DKQ03';
  end if;
  if v_o.closed_at is not null then
    raise exception 'the rest of this order is closed' using errcode = 'DKQ16', detail = 'closed';
  end if;
  if exists (select 1 from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'draft') then
    raise exception 'an amendment is already open' using errcode = 'DKQ03';
  end if;
  select * into v_last from public.customer_order_revisions r
   where r.order_id = v_o.id order by r.revision desc limit 1;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id, header)
  values (v_o.id, v_o.workspace_id, v_last.revision + 1, v_last.ordered_on, v_last.requested_on,
          v_last.buyer_reference, v_last.notes, v_last.frozen -> 'lines_input', v_last.payment_term_profile_id,
          v_last.header || jsonb_build_object('currency', public.customer_order_revision_currency(v_last)))
  returning * into v_new;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_new.revision, 'version', v_new.draft_version);
end
$function$;
revoke execute on function public.amend_customer_order_v1(uuid, uuid) from public, anon;

create function public.close_customer_order_rest_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_left numeric;
  v_ordered numeric;
  v_delivered numeric;
  v_units int;
  v_lines jsonb;
  v_dry jsonb;
  v_over bigint;
  v_frozen jsonb;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  if p_request_id is null then
    raise exception 'a request identity is needed' using errcode = 'DKQ06', detail = 'request_id';
  end if;
  if v_reason = '' or char_length(v_reason) > 500 then
    raise exception 'a closed rest says why, in at most 500 characters' using errcode = 'DKQ06', detail = 'reason';
  end if;
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.order_type = 'return' then
    raise exception 'a return order delivers no goods' using errcode = 'DKQ11';
  end if;
  if v_o.closed_at is not null then
    -- the same request again answers what the first one did
    if v_o.close_request_id = p_request_id and v_o.close_reason = v_reason and v_o.closed_by_member_id = v_actor.id then
      return jsonb_build_object('order_id', v_o.id, 'revision', v_o.closed_revision,
        'ordered', trim_scale(v_o.closed_ordered)::text, 'delivered', trim_scale(v_o.closed_delivered)::text);
    end if;
    raise exception 'the rest of this order is closed' using errcode = 'DKQ16', detail = 'closed';
  end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'the whole order is invoiced: it keeps its rest' using errcode = 'DKQ16', detail = 'invoiced';
  end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order has a rest to close' using errcode = 'DKQ03';
  end if;
  v_rev := public.customer_order_in_force(v_o.id);
  if v_rev.revision is distinct from p_revision then
    raise exception 'the order changed since it was read' using errcode = 'DKQ02';
  end if;

  -- each goods line with what left of it; a quantity over several units adds up to nothing readable
  select sum(g.quantity_left), sum((e ->> 'quantity')::numeric), sum((e ->> 'quantity')::numeric - g.quantity_left),
         count(distinct coalesce(e #>> '{unit,code}', ''))
    into v_left, v_ordered, v_delivered, v_units
    from jsonb_array_elements(v_rev.lines) e
    join public.order_goods_left(v_o.id) g on g.line_id = e ->> 'line_id';
  if coalesce(v_left, 0) = 0 then
    raise exception 'everything was delivered: there is no rest to close' using errcode = 'DKQ16', detail = 'nothing_left';
  end if;
  if v_delivered = 0 then
    raise exception 'nothing was delivered yet: cancel the order' using errcode = 'DKQ16', detail = 'nothing_delivered';
  end if;
  select jsonb_agg(case when g.line_id is null then x.e
                        else x.e || jsonb_build_object('quantity',
                               trim_scale((x.e ->> 'quantity')::numeric - g.quantity_left)::text) end order by x.pos)
    into v_lines
    from jsonb_array_elements(v_rev.lines) with ordinality x (e, pos)
    left join public.order_goods_left(v_o.id) g on g.line_id = x.e ->> 'line_id'
   where g.line_id is null or (x.e ->> 'quantity')::numeric > g.quantity_left;

  -- the total of what was delivered, worked out as a confirmation does; the prices are the order's own
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_o.subject_member_id, v_lines, v_rev.ordered_on);
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the order is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if public.customer_order_revision_currency(v_rev) is distinct from (v_dry #>> '{result,currency}') then
    raise exception 'the order is in another currency than the business prices in' using errcode = 'DKQ06',
      detail = 'currency';
  end if;
  v_over := (select coalesce(sum(a.counted_minor), 0) from public.customer_order_advances(v_o) a)
            - (v_dry #>> '{result,total_cents}')::bigint;
  if v_over > 0 then
    raise exception 'more was paid in advance than the delivered goods cost: pay the difference back first'
      using errcode = 'DKQ16', detail = 'advance,' || v_over::text;
  end if;

  v_frozen := v_rev.frozen || jsonb_build_object(
    'revision', v_rev.revision + 1, 'lines_input', v_lines, 'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'));
  update public.customer_order_revisions set superseded_at = now() where id = v_rev.id;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id,
     header, status, frozen, confirmed_at, confirmed_by_member_id, content_digest)
  values (v_o.id, v_o.workspace_id, v_rev.revision + 1, v_rev.ordered_on, v_rev.requested_on, v_rev.buyer_reference,
          v_rev.notes, v_lines, v_rev.payment_term_profile_id, v_rev.header, 'confirmed', v_frozen, now(), v_actor.id,
          encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex'));
  update public.customer_orders
     set closed_at = now(), close_reason = v_reason, closed_by_member_id = v_actor.id,
         closed_revision = v_rev.revision + 1, close_request_id = p_request_id,
         closed_ordered = case when v_units = 1 then v_ordered end,
         closed_delivered = case when v_units = 1 then v_delivered end
   where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision + 1,
    'ordered', case when v_units = 1 then trim_scale(v_ordered)::text end,
    'delivered', case when v_units = 1 then trim_scale(v_delivered)::text end);
end;
$function$;
revoke execute on function public.close_customer_order_rest_v1(uuid, uuid, integer, text, uuid) from public, anon;
grant execute on function public.close_customer_order_rest_v1(uuid, uuid, integer, text, uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1338);
