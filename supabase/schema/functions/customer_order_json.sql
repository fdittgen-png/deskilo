-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_json(o customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    -- the deposit that stands on the quote it was made from, null without one
    'deposit', public.quote_deposit_json(o.origin_quote_id),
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
    'created_at', coalesce(o.happened_at, o.created_datetime),
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        -- the goods go to another country than the customer's, while the VAT stays the customer's
        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
        -- what can be invoiced of its goods and what is missing; a return is never invoiced
        'goods_abroad', case when r.superseded_at is null and o.order_type <> 'return' then
          public.document_goods_abroad(o.workspace_id, o.subject_member_id, r.header, r.lines, null, o.id) end,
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
        -- what a draft still misses, by the names a refusal uses
        'missing', case when r.status = 'draft' then to_jsonb(public.document_lines_missing(r.workspace_id, r.lines)) else '[]'::jsonb end,
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        -- how each goods line is tracked, frozen at confirmation
        || public.customer_order_line_tracking(o, r)
        -- what the customer calls each goods line, frozen at confirmation
        || public.customer_order_line_customer_code(o, r)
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
      select 1 from public.order_goods_left(o.id) g where g.quantity_left > 0))
    -- the lots and pieces that left, by line, read from the movements
    || case when public.feature_effective(o.workspace_id, 'goodsDelivery') is true and o.order_type <> 'return'
            then jsonb_build_object('delivered_tracking', public.goods_delivery_tracking(o.workspace_id, 'order', o.id))
              -- the customer's codes of the units: how many a line needs today, and which ones left
              || public.goods_delivery_unit_codes_json(o.workspace_id, 'order', o.id)
            else '{}'::jsonb end;
$function$
