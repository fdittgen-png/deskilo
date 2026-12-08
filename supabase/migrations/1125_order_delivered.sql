-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a source kind more on goods_deliveries; deliver_goods_v1 patched by anchor; goods_delivered, invoice_sale_movements,
--  cancel_customer_order_v1 and customer_order_json restated; an app of the last release never delivers from an order and reads no new key)
--
-- #4623 SO4 -- goods are delivered from the order.
--   * deliver_goods_v1 takes `order` as its source: a confirmed or invoiced order delivers the goods lines of its revision
--     in force, read flat as a quote's (#4561), for the whole of a line or a part of it, never more than is left.
--   * What a line has had delivered is counted across the chain, whichever document a delivery was made from: an order
--     counts its quote's deliveries and its invoice's; an invoice counts its quote's and its order's. Nothing leaves twice.
--   * A quote with an order that stands delivers through its order, never beside it (DKJ02).
--   * An order's deliveries and its invoice's take turns under the order's lock, and an order whose invoice took its
--     goods out at issue (deliveries were off then) has nothing left to deliver.
--   * A void and a credit note bring back what an order's deliveries took, as they do a quote's (invoice_sale_movements).
--   * An order something was delivered from is not cancelled (DKQ03): its goods left, and its quote would deliver them
--     again; it is invoiced, and a credit note brings back what is returned.
--   * The order says whether goods are left to deliver on it: the list filters what is ordered and not delivered.

alter table public.goods_deliveries
  drop constraint goods_deliveries_source_kind_check,
  add constraint goods_deliveries_source_kind_check check (source_kind in ('invoice', 'quote', 'order'));

-- ── what a source line has had delivered ─────────────────────────────────────────────────────────────────────────────
-- restates 1068: the order is a source, and the chain quote, order, invoice counts its deliveries together
create or replace function public.goods_delivered(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns table (line_id uuid, delivered numeric)
language sql stable security definer set search_path = public as $fn$
  with chain (kind, id) as (
    select p_source_kind, p_source_id
    -- an invoice made from a quote counts what the quote delivered (the conversion keeps the line ids, 0828)
    union select 'quote', c.quote_id from public.customer_quote_conversions c
     where p_source_kind = 'invoice' and c.workspace_id = p_workspace_id and c.invoice_id = p_source_id
    -- an invoice made from an order counts what the order delivered (1122 keeps the line ids)
    union select 'order', i.order_id from public.customer_order_invoicings i
     where p_source_kind = 'invoice' and i.workspace_id = p_workspace_id and i.invoice_id = p_source_id
    -- an order counts what its quote delivered before it existed, and what its invoice delivered
    union select 'quote', o.origin_quote_id from public.customer_orders o
     where p_source_kind = 'order' and o.workspace_id = p_workspace_id and o.id = p_source_id and o.origin_quote_id is not null
    union select 'invoice', i.invoice_id from public.customer_order_invoicings i
     where p_source_kind = 'order' and i.workspace_id = p_workspace_id and i.order_id = p_source_id
  )
  select gl.line_id, sum(gl.quantity)
    from public.goods_delivery_lines gl
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
    join chain c on c.kind = d.source_kind and c.id = d.source_id
   where gl.workspace_id = p_workspace_id
   group by gl.line_id;
$fn$;
revoke execute on function public.goods_delivered(uuid, text, uuid) from public, anon, authenticated;

-- restates 1068: the sales an order's deliveries wrote are its invoice's too
create or replace function public.invoice_sale_movements(p_workspace_id uuid, p_invoice_id uuid)
returns table (movement_id uuid, invoice_line_id uuid)
language sql stable security definer set search_path = public as $fn$
  select x.id, x.invoice_line_id
    from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id
     and x.reason = 'sale' and x.invoice_line_id is not null
  union
  select gm.movement_id, gl.line_id
    from public.customer_quote_conversions c
    join public.goods_deliveries d on d.workspace_id = c.workspace_id and d.source_kind = 'quote' and d.source_id = c.quote_id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
    join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
   where c.workspace_id = p_workspace_id and c.invoice_id = p_invoice_id
  union
  select gm.movement_id, gl.line_id
    from public.customer_order_invoicings i
    join public.goods_deliveries d on d.workspace_id = i.workspace_id and d.source_kind = 'order' and d.source_id = i.order_id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
    join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
   where i.workspace_id = p_workspace_id and i.invoice_id = p_invoice_id;
$fn$;
revoke execute on function public.invoice_sale_movements(uuid, uuid) from public, anon, authenticated;

-- ── the order says what is left to deliver ──────────────────────────────────────────────────────────────────────────
-- restates 1122: an order that stands says whether goods are left to deliver on its revision in force
create or replace function public.customer_order_json(o public.customer_orders) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    'origin_quote_reference', (select q.reference from public.customer_quotes q where q.id = o.origin_quote_id),
    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb),
    'invoicing', (select jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number, 'invoiced_at', i.invoiced_at)
      from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = o.id),
    'goods_to_deliver', o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) e
       where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
         and e ->> 'supply' = 'goods'
         and (e ->> 'quantity')::numeric > coalesce((
               select g.delivered from public.goods_delivered(o.workspace_id, 'order', o.id) g
                where g.line_id::text = e ->> 'line_id'), 0)));
$fn$;
revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

-- ── an order whose goods left is not cancelled ──────────────────────────────────────────────────────────────────────────
-- restates 1115: an order something was delivered from is not cancelled (its goods left the stock, and its quote would
-- deliver them again): it is invoiced, and a credit note brings back what is returned
create or replace function public.cancel_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare v_o public.customer_orders;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order that was not invoiced is cancelled' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.goods_deliveries d
              where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id) then
    raise exception 'goods were delivered from this order: invoice it' using errcode = 'DKQ03';
  end if;
  if char_length(coalesce(btrim(p_reason), '')) > 500 then
    raise exception 'the reason is too long' using errcode = 'DKQ06', detail = 'reason';
  end if;
  delete from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'draft';
  update public.customer_orders
     set status = 'cancelled', cancelled_at = now(), cancel_reason = coalesce(btrim(p_reason), '')
   where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'status', 'cancelled');
end
$fn$;
revoke execute on function public.cancel_customer_order_v1(uuid, uuid, text) from public, anon;
grant execute on function public.cancel_customer_order_v1(uuid, uuid, text) to authenticated;

-- ── deliver_goods_v1 (1068) delivers from an order, by anchor ─────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1125: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.deliver_goods_v1(uuid,text,uuid,jsonb,uuid)'::regprocedure);
  -- a quote with an order that stands delivers through its order
  v_def := pg_temp.anchor_once(v_def,
    E'     where q.id = p_source_id and q.workspace_id = p_workspace_id and q.status = ''accepted'' for update;\n',
    E'     where q.id = p_source_id and q.workspace_id = p_workspace_id and q.status = ''accepted''\n'
    || E'       and not exists (select 1 from public.customer_orders o\n'
    || E'                        where o.origin_quote_id = q.id and o.status <> ''cancelled'')\n'
    || E'       for update;\n',
    'the quote source');
  -- the order source: its revision in force, read flat as a quote's lines
  v_def := pg_temp.anchor_once(v_def,
    E'    end if;\n  end if;\n  if v_src is null or jsonb_typeof(p_lines) <> ''array''',
    E'    end if;\n'
    || E'  elsif p_source_kind = ''order'' then\n'
    || E'    -- #4623 SO4: a confirmed or invoiced order delivers the lines of its revision in force\n'
    || E'    perform 1 from public.customer_orders o\n'
    || E'     where o.id = p_source_id and o.workspace_id = p_workspace_id and o.status in (''confirmed'', ''invoiced'')\n'
    || E'       for update;\n'
    || E'    if found then\n'
    || E'      select jsonb_agg(jsonb_build_object(\n'
    || E'               ''supply'', e ->> ''supply'',\n'
    || E'               ''commercial'', jsonb_build_object(''line_id'', e ->> ''line_id'', ''quantity'', e ->> ''quantity'', ''unit'', e -> ''unit''),\n'
    || E'               ''stock'', jsonb_strip_nulls(jsonb_build_object(''item_id'', e ->> ''item_id'', ''variant_id'', e ->> ''variant_id''))))\n'
    || E'        into v_src\n'
    || E'        from public.customer_order_revisions rv\n'
    || E'        cross join lateral jsonb_array_elements(rv.lines) e\n'
    || E'       where rv.order_id = p_source_id and rv.status = ''confirmed'' and rv.superseded_at is null;\n'
    || E'    end if;\n'
    || E'  end if;\n  if v_src is null or jsonb_typeof(p_lines) <> ''array''',
    'the sources');
  -- an invoice made from an order is delivered under the order's lock too: an order's deliveries and its invoice's
  -- take turns, so the chain is never delivered beyond its lines
  v_def := pg_temp.anchor_once(v_def,
    E'    v_invoice := p_source_id;\n',
    E'    v_invoice := p_source_id;\n'
    || E'    perform 1 from public.customer_orders o\n'
    || E'     where o.workspace_id = p_workspace_id\n'
    || E'       and o.id in (select i.order_id from public.customer_order_invoicings i\n'
    || E'                     where i.workspace_id = p_workspace_id and i.invoice_id = p_source_id)\n'
    || E'       for update;\n',
    'the invoice source');
  -- an order whose invoice took its goods out at issue (deliveries were off then) has nothing left either
  v_def := pg_temp.anchor_once(v_def,
    E'    if v_invoice is not null and exists (\n'
    || E'         select 1 from public.stock_movements x\n'
    || E'          where x.workspace_id = p_workspace_id and x.invoice_id = v_invoice and x.invoice_line_id = v_line_id\n',
    E'    if exists (\n'
    || E'         select 1 from public.stock_movements x\n'
    || E'          where x.workspace_id = p_workspace_id and x.invoice_line_id = v_line_id\n'
    || E'            and x.invoice_id = coalesce(v_invoice, (select i.invoice_id from public.customer_order_invoicings i\n'
    || E'                                                     where p_source_kind = ''order'' and i.workspace_id = p_workspace_id\n'
    || E'                                                       and i.order_id = p_source_id))\n',
    'the issued-before check');
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1125);
