-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions and one new field on a line of a purchase order and of the terms two linked businesses share; an app of the
-- last release does not read the field and sends, accepts and receives as before)
--
-- An order to a linked business names the supplier's code of a line only when exactly one fits it, and what is on its way
-- counts each piece once.
--
--   * interworkspace_purchase_code, internal: the one code that fits an item, or that there are several.
--   * purchase_line_says_no_code, internal: whether the buyer has to say in the text of the line which size is meant.
--   * interworkspace_purchase_terms and purchase_order_json carry the answer as several_codes.
--   * interworkspace_shipment takes goods that were refused and taken back off once.

-- The code of the supplier that fits an item without a chosen variant: the only active one, else the only one that names no
-- variant, else the preferred of those. several: there are codes and none of them fits alone.
create function public.interworkspace_purchase_code(p_workspace_id uuid, p_supplier uuid, p_item uuid)
 returns table(code text, several boolean)
 language sql
 stable security definer
 set search_path to ''
as $function$
  select f.code, f.codes > 0 and f.code is null
    from (select count(*) as codes,
                 case when count(*) = 1 then min(m.article_ref)
                      when count(*) filter (where m.variant_id is null) = 1 then min(m.article_ref) filter (where m.variant_id is null)
                      when count(*) filter (where m.variant_id is null and m.preferred) = 1
                        then min(m.article_ref) filter (where m.variant_id is null and m.preferred) end as code
            from public.supplier_item_mappings m
           where m.workspace_id = p_workspace_id and m.supplier_id = p_supplier and m.item_id = p_item and m.active) f;
$function$;
revoke execute on function public.interworkspace_purchase_code(uuid, uuid, uuid) from public, anon, authenticated;

-- Whether a line of this order for p_item would reach the linked supplier without a code because there are several. Asked while
-- the order can still be sent to it; an order that goes out as a document names no code at all.
create function public.purchase_line_says_no_code(p_order public.purchase_orders, p_item uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to ''
as $function$
  select case when p_item is null or p_order.state not in ('draft', 'sent') then false
    else exists (select 1 from public.party_links k where k.workspace_id = p_order.workspace_id and k.supplier_id = p_order.supplier_id and k.state = 'confirmed')
     and public.feature_effective(p_order.workspace_id, 'interWorkspaceOrders') is true
     and not exists (select 1 from public.interworkspace_orders x where x.purchase_order_id = p_order.id and x.state = 'linked')
     and (select c.several from public.interworkspace_purchase_code(p_order.workspace_id, p_order.supplier_id, p_item) c) end;
$function$;
revoke execute on function public.purchase_line_says_no_code(public.purchase_orders, uuid) from public, anon, authenticated;

-- restates 1411
CREATE OR REPLACE FUNCTION public.interworkspace_purchase_terms(p_order purchase_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('reference', coalesce(p_order.document_number, p_order.reference),
    'issued_on', (p_order.sent_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date, 'wanted_on', p_order.expected_on,
    'currency', p_order.currency,
    'net_cents', (select sum(round(l.quantity * l.unit_price_cents))::bigint from public.purchase_order_lines l where l.order_id = p_order.id),
    'lines', (select jsonb_agg(jsonb_build_object('id', l.id, 'description', l.description, 'quantity', trim_scale(l.quantity)::text,
        'unit', case when l.unit <> '' then jsonb_build_object('code', l.unit, 'label', coalesce(
          (select u.label from public.workspace_units u where u.workspace_id = l.workspace_id and u.code = l.unit), l.unit)) end,
        'unit_price_cents', l.unit_price_cents,
        'article_code', c.code, 'several_codes', case when c.several then true end) order by l.line_no)
      from public.purchase_order_lines l
     cross join lateral public.interworkspace_purchase_code(l.workspace_id, p_order.supplier_id, l.service_id) c
     where l.order_id = p_order.id)))
    from public.workspaces w where w.id = p_order.workspace_id;
$function$;
revoke execute on function public.interworkspace_purchase_terms(public.purchase_orders) from public, anon;

-- restates 1442
CREATE OR REPLACE FUNCTION public.interworkspace_shipment(p_order interworkspace_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with told as (
    select d.number, d.delivered_on, d.left_out, d.carrier_name, d.tracking_code, l.id, l.line_no,
           (e ->> 'quantity')::numeric as quantity, coalesce((e ->> 'taken_back')::numeric, 0) as back,
           l.rejected_quantity, l.received_quantity + l.rejected_quantity as booked,
           coalesce(sum((e ->> 'quantity')::numeric) over (partition by l.id order by d.number range unbounded preceding exclude group), 0) as earlier
      from public.interworkspace_deliveries d
      left join lateral jsonb_array_elements(d.lines) e on true
      left join public.purchase_order_lines l on l.order_id = p_order.purchase_order_id and l.id = (e ->> 'line')::uuid
     where d.order_id = p_order.id
  ), per_line as (
    select l.id, l.line_no, l.seller_ships_on, coalesce(t.shipped, 0) as shipped,
           greatest(coalesce(t.shipped, 0) - l.received_quantity - l.rejected_quantity + least(l.rejected_quantity, coalesce(t.refused_back, 0)), 0) as on_the_way,
           case when o.state in ('sent', 'partly_received') and o.closed_at is null then greatest(l.quantity - l.received_quantity - l.rejected_quantity, 0) else 0 end as open
      from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
      left join (select x.id, sum(x.quantity - x.back) as shipped,
                        -- goods taken back can be the refused ones only in a parcel the buyer's bookings reach, and a parcel
                        -- taken back whole only when as much was refused: else it was called back before it arrived
                        sum(x.back) filter (where x.earlier < x.booked and (x.back < x.quantity or x.quantity <= x.rejected_quantity)) as refused_back
                   from told x where x.id is not null group by x.id) t on t.id = l.id
     where o.id = p_order.purchase_order_id
  )
  select case when o.seller_ships_on is not null or exists (select 1 from told) or exists (select 1 from per_line p where p.seller_ships_on is not null) then
      jsonb_build_object('ships_on', o.seller_ships_on,
        'lines', (select jsonb_agg(jsonb_build_object('id', p.id, 'line_no', p.line_no, 'ships_on', p.seller_ships_on, 'shipped', trim_scale(p.shipped)::text,
            'on_the_way', trim_scale(p.on_the_way)::text, 'proposed', trim_scale(least(p.on_the_way, p.open))::text) order by p.line_no) from per_line p),
        'deliveries', (select coalesce(jsonb_agg(g.said order by g.number), '[]') from (
            select t.number, jsonb_build_object('number', t.number, 'delivered_on', t.delivered_on, 'carrier_name', t.carrier_name, 'tracking_code', t.tracking_code,
                'left_out', nullif(t.left_out, 0), 'taken_back', case when bool_and(t.back >= t.quantity) then true end,
                'lines', coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'line_no', t.line_no, 'quantity', trim_scale(t.quantity)::text,
                  'taken_back', trim_scale(nullif(t.back, 0))::text) order by t.line_no) filter (where t.id is not null), '[]')) as said
              from told t group by t.number, t.delivered_on, t.carrier_name, t.tracking_code, t.left_out) g)) end
    from public.purchase_orders o where o.id = p_order.purchase_order_id;
$function$;
revoke execute on function public.interworkspace_shipment(public.interworkspace_orders) from public, anon;

-- restates 1402
CREATE OR REPLACE FUNCTION public.purchase_order_json(p_order uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', o.id, 'reference', o.reference, 'year', o.year, 'number', o.number, 'document_number', o.document_number,
    'supplier_id', o.supplier_id, 'supplier_name', s.name, 'state', o.state,
    'currency', o.currency, 'expected_on', o.expected_on, 'seller_ships_on', o.seller_ships_on, 'note', o.note,
    'recipient_email', o.recipient_email, 'revision', o.revision,
    'sent_at', o.sent_at, 'sent_via', o.sent_via, 'cancelled_at', o.cancelled_at,
    'cancel_reason', o.cancel_reason,
    'closed_at', o.closed_at, 'close_reason', o.close_reason, 'created_at', o.created_datetime,
    'accepted_cents', public.purchase_order_expected_cents(o.id),
    'lines', coalesce((select jsonb_agg(jsonb_build_object(
               'line_no', l.line_no, 'service_id', l.service_id, 'description', l.description,
               'quantity', l.quantity, 'unit', l.unit, 'unit_price_cents', l.unit_price_cents,
               'vat_rate_percent', l.vat_rate_percent, 'received_quantity', l.received_quantity,
               'rejected_quantity', l.rejected_quantity, 'seller_ships_on', l.seller_ships_on,
               'several_codes', public.purchase_line_says_no_code(o, l.service_id))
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
revoke execute on function public.purchase_order_json(uuid) from public, anon;

select public.set_deskilo_schema_version(1451);
