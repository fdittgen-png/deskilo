-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table, new functions; an app of the last release shows a purchase order ordered at a linked business like any
-- other ordered one. A quote accepted there it shows as accepted, with the source "Other" and, not knowing better, as recorded
-- by the issuer: no page breaks, and the next release says who answered)
--
-- One order kept by two linked businesses of this installation, each with its own document.
--
--   * interworkspace_orders joins the seller's quote and sales order with the buyer's purchase order, each at most once.
--   * propose_counterpart_v1 offers a sent quote, a confirmed sales order or a sent purchase order to the other business: its
--     terms alone, built from a list of allowed keys. A quote sent again is a new version of the same row.
--   * A proposal belongs to the two businesses it was made between. Proposed to another business, the document gets a row of its
--     own there and the earlier one ends.
--   * accept_counterpart_v1 makes the receiver's document with the receiver's own save function and rights: of a quote an
--     ordered purchase order and the answer on the quote; of a purchase order a draft sales order; of a sales order a draft
--     purchase order. The same answer comes back however often it is asked.
--   * refuse_counterpart_v1 sends it back with a reason. counterparts_v1 reads a side's rows; my_waiting_v1 counts those to answer.
--   * add_counterpart_item_v1 makes an item of the buyer, and the supplier's article, from a line that named none of its own.
--
-- Refusals: DKG01 the caller's own business has switched this off: nothing new is proposed, accepted or added, while sending
-- back and reading go on; DKQ22 the two are not joined for this (no_link, copy, feature); DKQ19 the terms cannot be handed over (currency,
-- document, line_N_price: the line has no price in whole cents that gives its total); DKQ20 the proposal is not the current one or
-- was answered (stale, answered); DKQ21 the line needs no item (service).
--
-- No bill, invoice, posting or payment is made here.

-- ── the table ───────────────────────────────────────────────────────────────────────────────────────────

create table public.interworkspace_orders (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  buyer_workspace_id uuid not null references public.workspaces(id) on delete cascade,
  billing_link_id uuid not null,
  party_link_id uuid not null,
  origin text not null check (origin in ('quote', 'sales_order', 'purchase_order')),
  quote_id uuid,
  sales_order_id uuid,
  purchase_order_id uuid references public.purchase_orders(id) on delete set null,
  state text not null default 'proposed' check (state in ('proposed', 'linked', 'refused', 'ended')),
  sync_state text not null default 'in_sync' check (sync_state in ('in_sync')),
  version integer not null default 1 check (version >= 1),
  document_revision integer not null check (document_revision >= 1),
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  digest text not null,
  history jsonb not null default '[]' check (jsonb_typeof(history) = 'array'),
  proposed_by uuid references public.members(id) on delete set null,
  proposed_at timestamptz not null default now(),
  proposed_request_id uuid not null,
  answered_by uuid references public.members(id) on delete set null,
  answered_at timestamptz,
  answered_request_id uuid,
  reason text not null default '' check (char_length(reason) <= 500),
  items jsonb not null default '{}' check (jsonb_typeof(items) = 'object'),
  check (buyer_workspace_id <> workspace_id),
  check (state = 'ended' or (state = 'refused') = (reason <> '')),
  check (state = 'ended' or (state = 'proposed') = (answered_at is null)),
  foreign key (workspace_id, quote_id) references public.customer_quotes(workspace_id, id) on delete set null (quote_id),
  foreign key (workspace_id, sales_order_id) references public.customer_orders(workspace_id, id) on delete set null (sales_order_id)
);
select public.ensure_system_columns('interworkspace_orders');
select public.ensure_table_guards('public.interworkspace_orders', array['issueInvoices']);
-- read through counterparts_v1 alone, which gives each side its own document and never the other's
revoke all on public.interworkspace_orders from public, anon, authenticated;
-- a document has one row with each business and, of them all, at most one that is not ended
create unique index interworkspace_orders_quote_key on public.interworkspace_orders (quote_id) where state <> 'ended';
create unique index interworkspace_orders_sales_order_key on public.interworkspace_orders (sales_order_id) where state <> 'ended';
create unique index interworkspace_orders_purchase_order_key on public.interworkspace_orders (purchase_order_id) where state <> 'ended';
create unique index interworkspace_orders_quote_pair_key on public.interworkspace_orders (quote_id, buyer_workspace_id);
create unique index interworkspace_orders_sales_order_pair_key on public.interworkspace_orders (sales_order_id, buyer_workspace_id);
create unique index interworkspace_orders_purchase_order_pair_key on public.interworkspace_orders (purchase_order_id, workspace_id);
create index interworkspace_orders_buyer_idx on public.interworkspace_orders (buyer_workspace_id, state);
create index interworkspace_orders_seller_idx on public.interworkspace_orders (workspace_id, state);

comment on table public.interworkspace_orders is
  'One order of two linked businesses: workspace_id sells, buyer_workspace_id buys, each with its own document. The two never change. Written and read through functions alone.';
comment on column public.interworkspace_orders.billing_link_id is 'The seller''s link to its customer (billing_party_links) at the proposal; the order reads as ended once it is no longer confirmed.';
comment on column public.interworkspace_orders.party_link_id is 'The buyer''s link to its supplier (party_links) at the proposal; the order reads as ended once it is no longer confirmed.';
comment on column public.interworkspace_orders.document_revision is 'The revision of the proposed document that the payload states.';
comment on column public.interworkspace_orders.payload is
  'The terms and all the other side reads: reference, issued_on, valid_until, wanted_on, currency, net_cents and lines (id, description, quantity, unit, unit_price_cents, article_code, service).';
comment on column public.interworkspace_orders.items is
  'The items the buyer made from lines, by the line''s id: item_id and what the line named then. Read by the buyer''s side alone.';
comment on column public.interworkspace_orders.history is 'The earlier versions, oldest first: version, revision, payload, digest, proposed_at and the reason they were sent back for.';

-- the two businesses of an order stay the ones it was made between
create or replace function public.interworkspace_orders_pair_kept()
returns trigger language plpgsql set search_path = '' as $fn$
begin
  if (new.workspace_id, new.buyer_workspace_id) is distinct from (old.workspace_id, old.buyer_workspace_id) then
    raise exception 'a linked order keeps its two businesses' using errcode = 'DKQ05';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.interworkspace_orders_pair_kept() from public, anon, authenticated;
create trigger interworkspace_orders_pair_kept before update on public.interworkspace_orders
  for each row execute function public.interworkspace_orders_pair_kept();

-- ── the pair ────────────────────────────────────────────────────────────────────────────────────────────

-- The two links that join a seller and a buyer, held to the end of the transaction: the seller has the buyer as a customer and
-- the buyer the seller as a supplier, both confirmed. A customer or a supplier that is named has to be the linked one. Refuses
-- without them (no_link), between a copy and a live business (copy), and with the feature or the documents off (feature).
create or replace function public.interworkspace_pair(p_seller uuid, p_buyer uuid, p_quote boolean, p_member uuid default null, p_supplier uuid default null)
returns table (billing_link_id uuid, member_id uuid, party_link_id uuid, supplier_id uuid)
language plpgsql security definer set search_path = '' as $fn$
begin
  if p_seller is not null and p_buyer is not null then
    perform public.business_link_pair_lock(p_seller, p_buyer);
    -- ending a link takes no pair lock but writes its row: held here, the end waits for this or was before it
    select l.id, l.member_id into billing_link_id, member_id from public.billing_party_links l
     where l.workspace_id = p_seller and l.target_workspace_id = p_buyer and l.state = 'confirmed'
       and (p_member is null or l.member_id = p_member) order by l.id limit 1 for share;
    select l.id, l.supplier_id into party_link_id, supplier_id from public.party_links l
     where l.workspace_id = p_buyer and l.target_workspace_id = p_seller and l.subject_kind = 'supplier' and l.state = 'confirmed'
       and (p_supplier is null or l.supplier_id = p_supplier) order by l.id limit 1 for share;
  end if;
  if billing_link_id is null or party_link_id is null then
    raise exception 'the two businesses are not linked both ways' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  if exists (select 1 from public.workspaces s join public.workspaces b on b.id = p_buyer
              where s.id = p_seller and (s.environment = 'dev') <> (b.environment = 'dev')) then
    raise exception 'a copy of a business hands nothing to a live one' using errcode = 'DKQ22', detail = 'copy';
  end if;
  if (public.feature_effective(p_seller, 'interWorkspaceOrders') and public.feature_effective(p_seller, 'salesOrders')
      and (not p_quote or public.feature_effective(p_seller, 'customerQuotes'))
      and public.feature_effective(p_buyer, 'interWorkspaceOrders') and public.feature_effective(p_buyer, 'purchases')
      and public.feature_effective(p_buyer, 'purchaseOrders')) is not true then
    raise exception 'orders with linked businesses are not switched on at both' using errcode = 'DKQ22', detail = 'feature';
  end if;
  return next;
end;
$fn$;
revoke execute on function public.interworkspace_pair(uuid, uuid, boolean, uuid, uuid) from public, anon, authenticated;

-- Whether both links of an order are still confirmed and join its own two businesses, and the order was not ended.
create or replace function public.interworkspace_stands(p_order public.interworkspace_orders)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select p_order.state <> 'ended'
     and exists (select 1 from public.billing_party_links l where l.id = p_order.billing_link_id and l.state = 'confirmed'
                    and l.workspace_id = p_order.workspace_id and l.target_workspace_id = p_order.buyer_workspace_id)
     and exists (select 1 from public.party_links l where l.id = p_order.party_link_id and l.state = 'confirmed' and l.subject_kind = 'supplier'
                    and l.workspace_id = p_order.buyer_workspace_id and l.target_workspace_id = p_order.workspace_id);
$fn$;
revoke execute on function public.interworkspace_stands(public.interworkspace_orders) from public, anon, authenticated;

-- Stops whoever may write neither side of a linked order in the business, before anything is looked up. Which side it takes is
-- asked by the guard of that side.
create or replace function public.interworkspace_writer(p_workspace_id uuid)
returns void language plpgsql stable security definer set search_path = '' as $fn$
begin
  if (public.has_permission(p_workspace_id, 'issueInvoices') or public.has_permission(p_workspace_id, 'managePurchases')) is not true then
    raise exception 'linked orders are written by whoever writes the orders of the business' using errcode = 'DKN01';
  end if;
end;
$fn$;
revoke execute on function public.interworkspace_writer(uuid) from public, anon, authenticated;

-- Whether the document is still as it was proposed: the quote's current sent revision with no change begun, the sales order's
-- confirmed revision, the purchase order as it was sent.
create or replace function public.interworkspace_current(p_order public.interworkspace_orders)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select case p_order.origin
    when 'quote' then exists (select 1 from public.customer_quotes q join public.customer_quote_revisions r on r.quote_id = q.id
      where q.id = p_order.quote_id and q.status = 'sent' and r.status = 'sent' and r.superseded_at is null and r.revision = p_order.document_revision
        and not exists (select 1 from public.customer_quote_revisions d where d.quote_id = q.id and d.status = 'draft'))
    when 'sales_order' then exists (select 1 from public.customer_orders o join public.customer_order_revisions r on r.order_id = o.id
      where o.id = p_order.sales_order_id and o.status = 'confirmed' and r.status = 'confirmed' and r.superseded_at is null
        and r.revision = p_order.document_revision)
    else exists (select 1 from public.purchase_orders o where o.id = p_order.purchase_order_id and o.state = 'sent') end;
$fn$;
revoke execute on function public.interworkspace_current(public.interworkspace_orders) from public, anon, authenticated;

-- What the caller may do with linked orders in a business: sells with the right to issue, buys with the right to purchase, and
-- adds the items of what it buys with the two rights and the stock that create_stock_item_v1 asks for.
create or replace function public.interworkspace_rights(p_workspace_id uuid, out sells boolean, out buys boolean, out adds boolean)
language sql stable security definer set search_path = '' as $fn$
  select f.yes and public.feature_effective(p_workspace_id, 'salesOrders') and public.has_permission(p_workspace_id, 'issueInvoices'),
         f.yes and public.feature_effective(p_workspace_id, 'purchases') and public.feature_effective(p_workspace_id, 'purchaseOrders')
           and public.has_permission(p_workspace_id, 'managePurchases'),
         f.yes and public.feature_effective(p_workspace_id, 'purchases') and public.feature_effective(p_workspace_id, 'purchaseOrders')
           and public.has_permission(p_workspace_id, 'managePurchases') and public.feature_effective(p_workspace_id, 'stockManagement')
           and public.has_permission(p_workspace_id, 'manageServices') and public.has_permission(p_workspace_id, 'manageStock')
    from (select auth.uid() is not null and not public.mcp_is_delegated()
                 and public.feature_effective(p_workspace_id, 'interWorkspaceOrders') as yes) f;
$fn$;
revoke execute on function public.interworkspace_rights(uuid) from public, anon, authenticated;

-- ── the terms ───────────────────────────────────────────────────────────────────────────────────────────

-- The seller's own code of an item, the one it orders and sells by; null without one.
create or replace function public.interworkspace_seller_code(p_workspace_id uuid, p_item uuid, p_variant uuid)
returns text language sql stable security definer set search_path = '' as $fn$
  select c.code from public.item_codes c
   where c.workspace_id = p_workspace_id and c.item_id = p_item and c.variant_id is not distinct from p_variant
   order by (c.kind = 'own') desc, (c.unit is null) desc, c.code limit 1;
$fn$;
revoke execute on function public.interworkspace_seller_code(uuid, uuid, uuid) from public, anon, authenticated;

-- The terms of a quote's or a sales order's frozen revision. Each line states a net price in whole cents after every discount:
-- the line's own where it is one, else its net total divided by the quantity. A line for which neither gives its total exactly
-- is refused by its number, so nothing is rounded unseen. A line the document knows as a service or a charge says so: one of the
-- catalogue, one tied to the premises, or one in a unit of time. A line typed as text says nothing, it may be either.
create or replace function public.interworkspace_sales_terms(p_workspace_id uuid, p_reference text, p_lines jsonb, p_frozen jsonb,
  p_issued_on date, p_valid_until date, p_wanted_on date)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_out jsonb := '[]';
  v_total bigint := 0;
  v_in jsonb;
  v_said jsonb;
  v_qty numeric;
  v_net bigint;
  v_cents numeric;
  n int;
begin
  if jsonb_array_length(p_lines) = 0 or jsonb_array_length(p_lines) <> jsonb_array_length(p_frozen -> 'lines') then
    raise exception 'the lines of the document cannot be handed over' using errcode = 'DKQ19', detail = 'document';
  end if;
  for n in 1 .. jsonb_array_length(p_lines) loop
    v_in := p_lines -> (n - 1);
    v_said := p_frozen -> 'lines' -> (n - 1) -> 'commercial';
    v_qty := (v_in ->> 'quantity')::numeric;
    v_net := (v_said #>> '{amounts,net_minor}')::bigint;
    v_cents := case when v_in ->> 'basis' = 'net' and (v_in ->> 'base_quantity')::numeric = 1 then (v_in ->> 'unit_price')::numeric * 100 end;
    if v_cents is null or v_cents <> trunc(v_cents) or round(v_qty * v_cents) <> v_net then v_cents := v_net / v_qty; end if;
    if v_cents is null or v_cents < 0 or v_cents <> trunc(v_cents) or round(v_qty * v_cents) <> v_net then
      raise exception 'line % has no price in whole cents that gives its total', n using errcode = 'DKQ19', detail = 'line_' || n || '_price';
    end if;
    v_total := v_total + v_net;
    v_out := v_out || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'id', v_in ->> 'line_id', 'description', v_in ->> 'description', 'quantity', v_in ->> 'quantity',
      'unit', case when v_in ? 'unit' then jsonb_build_object('code', v_in #>> '{unit,code}', 'label', v_in #>> '{unit,label}') end,
      'unit_price_cents', v_cents::bigint,
      'article_code', public.interworkspace_seller_code(p_workspace_id, (v_in ->> 'item_id')::uuid, (v_in ->> 'variant_id')::uuid),
      'service', case when v_in ->> 'service_id' is not null or v_in ->> 'supply' = 'property' or jsonb_typeof(v_in -> 'charge') = 'object'
        or v_in ->> 'supply' <> 'goods' and exists (select 1 from public.workspace_units u
             where u.workspace_id = p_workspace_id and u.code = v_in #>> '{unit,code}' and u.dimension = 'time') then true end)));
  end loop;
  if v_total is distinct from (select sum((t ->> 'net_cents')::bigint) from jsonb_array_elements(p_frozen #> '{totals,vat_totals}') t) then
    raise exception 'the lines do not give the total of the document' using errcode = 'DKQ19', detail = 'document';
  end if;
  return jsonb_strip_nulls(jsonb_build_object('reference', p_reference, 'issued_on', p_issued_on, 'valid_until', p_valid_until,
    'wanted_on', p_wanted_on, 'currency', p_frozen #>> '{totals,currency}', 'net_cents', v_total, 'lines', v_out));
end;
$fn$;
revoke execute on function public.interworkspace_sales_terms(uuid, text, jsonb, jsonb, date, date, date) from public, anon, authenticated;

-- The terms of a sent purchase order, with the supplier's article of each item the buyer has one for.
create or replace function public.interworkspace_purchase_terms(p_order public.purchase_orders)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_strip_nulls(jsonb_build_object('reference', coalesce(p_order.document_number, p_order.reference),
    'issued_on', (p_order.sent_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date, 'wanted_on', p_order.expected_on,
    'currency', p_order.currency,
    'net_cents', (select sum(round(l.quantity * l.unit_price_cents))::bigint from public.purchase_order_lines l where l.order_id = p_order.id),
    'lines', (select jsonb_agg(jsonb_build_object('id', l.id, 'description', l.description, 'quantity', trim_scale(l.quantity)::text,
        'unit', case when l.unit <> '' then jsonb_build_object('code', l.unit, 'label', coalesce(
          (select u.label from public.workspace_units u where u.workspace_id = l.workspace_id and u.code = l.unit), l.unit)) end,
        'unit_price_cents', l.unit_price_cents,
        'article_code', (select m.article_ref from public.supplier_item_mappings m
           where m.workspace_id = l.workspace_id and m.supplier_id = p_order.supplier_id and m.item_id = l.service_id and m.active
           order by (m.variant_id is null) desc, m.preferred desc, m.article_ref limit 1)) order by l.line_no)
      from public.purchase_order_lines l where l.order_id = p_order.id)))
    from public.workspaces w where w.id = p_order.workspace_id;
$fn$;
revoke execute on function public.interworkspace_purchase_terms(public.purchase_orders) from public, anon, authenticated;

-- What a newer version of the terms changed: the lines added, removed and changed by their id, the net total before, and
-- whether a day changed.
create or replace function public.interworkspace_terms_change(p_old jsonb, p_new jsonb)
returns jsonb language sql immutable set search_path = '' as $fn$
  select jsonb_build_object('net_cents_before', p_old -> 'net_cents',
           'dates', (p_old - array['lines', 'net_cents', 'reference', 'currency']) <> (p_new - array['lines', 'net_cents', 'reference', 'currency']),
           'added', coalesce(jsonb_agg(n.e -> 'id' order by n.i) filter (where o.e is null), '[]'),
           'removed', coalesce(jsonb_agg(o.e -> 'id' order by o.i) filter (where n.e is null), '[]'),
           'changed', coalesce(jsonb_agg(n.e -> 'id' order by n.i) filter (where o.e <> n.e), '[]'))
    from (select e, i from jsonb_array_elements(p_old -> 'lines') with ordinality x(e, i)) o
    full join (select e, i from jsonb_array_elements(p_new -> 'lines') with ordinality x(e, i)) n on n.e ->> 'id' = o.e ->> 'id';
$fn$;
revoke execute on function public.interworkspace_terms_change(jsonb, jsonb) from public, anon, authenticated;

-- ── propose and read ────────────────────────────────────────────────────────────────────────────────────

-- Proposes a document to the linked business at its other end: a quote's current sent revision, a confirmed sales order or a sent
-- purchase order, by whoever writes such a document. The same one again answers the row it has; a newer revision, or one that was
-- sent back, is its next version, and the earlier ones stay readable.
create or replace function public.propose_counterpart_v1(p_workspace_id uuid, p_kind text, p_document_id uuid, p_partner_id uuid, p_revision integer,
  p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_me uuid;
  v_customer uuid;
  v_quote public.customer_quotes;
  v_quote_rev public.customer_quote_revisions;
  v_sale public.customer_orders;
  v_sale_rev public.customer_order_revisions;
  v_purchase public.purchase_orders;
  v_pair record;
  v_terms jsonb;
  v_digest text;
  v_row public.interworkspace_orders;
  v_seller uuid;
  v_buyer uuid;
begin
  perform public.interworkspace_writer(p_workspace_id);
  if p_kind = 'quote' then
    v_me := (public.customer_quote_actor(p_workspace_id)).id;
    select q.subject_member_id into v_customer from public.customer_quotes q where q.id = p_document_id and q.workspace_id = p_workspace_id;
  elsif p_kind = 'sales_order' then
    v_me := (public.customer_order_actor(p_workspace_id)).id;
    select o.subject_member_id into v_customer from public.customer_orders o where o.id = p_document_id and o.workspace_id = p_workspace_id;
  elsif p_kind = 'purchase_order' then
    v_me := public.purchase_order_actor(p_workspace_id);
    select * into v_purchase from public.purchase_orders o where o.id = p_document_id and o.workspace_id = p_workspace_id;
  else
    raise exception 'unknown kind of document' using errcode = 'DKQ06', detail = 'kind';
  end if;
  if v_customer is null and v_purchase.id is null then raise exception 'unknown document' using errcode = 'DKQ01'; end if;
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  if p_kind = 'quote' then perform public.require_feature(p_workspace_id, 'salesOrders'); end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;

  -- the pair first, then the document's rows, then the document: accepting takes them in the same order. The pair is this customer
  -- or supplier and the business the caller named: one of them can be linked to several, and only the caller knows which is meant.
  if p_kind = 'purchase_order' then
    select * into v_pair from public.interworkspace_pair(p_partner_id, p_workspace_id, false, null, v_purchase.supplier_id);
    perform 1 from public.interworkspace_orders o where o.purchase_order_id = p_document_id order by o.id for update;
    select * into v_purchase from public.purchase_orders o where o.id = p_document_id for update;
    if v_purchase.state <> 'sent' or v_purchase.revision is distinct from p_revision then
      raise exception 'only a purchase order that was sent is proposed' using errcode = 'DKQ20', detail = 'stale';
    end if;
    v_terms := public.interworkspace_purchase_terms(v_purchase);
  else
    select * into v_pair from public.interworkspace_pair(p_workspace_id, p_partner_id, p_kind = 'quote', v_customer);
    perform 1 from public.interworkspace_orders o where p_document_id = case p_kind when 'quote' then o.quote_id else o.sales_order_id end
     order by o.id for update;
    if p_kind = 'quote' then
      select * into v_quote from public.customer_quotes q where q.id = p_document_id for update;
      select * into v_quote_rev from public.customer_quote_revisions r
       where r.quote_id = v_quote.id and r.revision = p_revision and r.status = 'sent' and r.superseded_at is null;
      if v_quote.status <> 'sent' or v_quote_rev.id is null then
        raise exception 'only the current sent revision is proposed' using errcode = 'DKQ20', detail = 'stale';
      end if;
      v_terms := public.interworkspace_sales_terms(p_workspace_id, v_quote.reference, v_quote_rev.lines, v_quote_rev.frozen, v_quote_rev.issued_on,
        v_quote_rev.valid_until, public.document_day(v_quote_rev.header ->> 'requested_on'));
    else
      select * into v_sale from public.customer_orders o where o.id = p_document_id for update;
      select * into v_sale_rev from public.customer_order_revisions r
       where r.order_id = v_sale.id and r.revision = p_revision and r.status = 'confirmed' and r.superseded_at is null;
      if v_sale.status <> 'confirmed' or v_sale.order_type = 'return' or v_sale_rev.id is null then
        raise exception 'only the current confirmed revision is proposed' using errcode = 'DKQ20', detail = 'stale';
      end if;
      v_terms := public.interworkspace_sales_terms(p_workspace_id, v_sale.reference, v_sale_rev.lines, v_sale_rev.frozen, v_sale_rev.ordered_on,
        null, v_sale_rev.requested_on);
    end if;
  end if;
  if exists (select 1 from public.workspaces w where w.id = p_partner_id and w.currency_code is distinct from v_terms ->> 'currency') then
    raise exception 'the two businesses do not use the same currency' using errcode = 'DKQ19', detail = 'currency';
  end if;

  v_digest := encode(sha256(convert_to(v_terms::text, 'UTF8')), 'hex');
  v_seller := case when p_kind = 'purchase_order' then p_partner_id else p_workspace_id end;
  v_buyer := case when p_kind = 'purchase_order' then p_workspace_id else p_partner_id end;
  if exists (select 1 from public.interworkspace_orders o where o.state = 'linked'
                and p_document_id = case p_kind when 'quote' then o.quote_id when 'sales_order' then o.sales_order_id else o.purchase_order_id end) then
    raise exception 'the document already has its counterpart' using errcode = 'DKQ20', detail = 'answered';
  end if;
  -- the proposal to another business ends with what it read; this one is looked for by the document and the two businesses
  update public.interworkspace_orders o set state = 'ended'
   where o.state <> 'ended' and (o.workspace_id, o.buyer_workspace_id) is distinct from (v_seller, v_buyer)
     and p_document_id = case p_kind when 'quote' then o.quote_id when 'sales_order' then o.sales_order_id else o.purchase_order_id end;
  select * into v_row from public.interworkspace_orders o
   where o.workspace_id = v_seller and o.buyer_workspace_id = v_buyer
     and p_document_id = case p_kind when 'quote' then o.quote_id when 'sales_order' then o.sales_order_id else o.purchase_order_id end for update;
  if v_row.id is null then
    insert into public.interworkspace_orders (workspace_id, buyer_workspace_id, billing_link_id, party_link_id, origin, quote_id, sales_order_id,
      purchase_order_id, document_revision, payload, digest, proposed_by, proposed_request_id)
    values (v_seller, v_buyer, v_pair.billing_link_id, v_pair.party_link_id, p_kind,
      v_quote.id, v_sale.id, v_purchase.id, p_revision, v_terms, v_digest, v_me, p_request_id)
    returning * into v_row;
  elsif v_row.state <> 'proposed' or v_row.document_revision <> p_revision or v_row.digest <> v_digest
        or v_row.billing_link_id <> v_pair.billing_link_id or v_row.party_link_id <> v_pair.party_link_id then
    update public.interworkspace_orders o set
      history = o.history || jsonb_build_array(jsonb_build_object('version', o.version, 'revision', o.document_revision, 'payload', o.payload,
        'digest', o.digest, 'proposed_at', o.proposed_at, 'reason', o.reason)),
      version = o.version + 1, document_revision = p_revision, payload = v_terms, digest = v_digest, state = 'proposed', reason = '',
      billing_link_id = v_pair.billing_link_id, party_link_id = v_pair.party_link_id, proposed_by = v_me, proposed_at = now(),
      proposed_request_id = p_request_id, answered_by = null, answered_at = null, answered_request_id = null
     where o.id = v_row.id returning * into v_row;
  end if;
  return jsonb_build_object('id', v_row.id, 'state', v_row.state, 'version', v_row.version);
end;
$fn$;
revoke execute on function public.propose_counterpart_v1(uuid, text, uuid, uuid, integer, uuid) from public, anon;
grant execute on function public.propose_counterpart_v1(uuid, text, uuid, uuid, integer, uuid) to authenticated;

-- The buyer's item behind an article code of a supplier; no row without one.
create or replace function public.interworkspace_buyer_item(p_workspace_id uuid, p_supplier uuid, p_code text)
returns table (item_id uuid, variant_id uuid) language sql stable security definer set search_path = '' as $fn$
  select m.item_id, m.variant_id from public.supplier_item_mappings m
   where m.workspace_id = p_workspace_id and m.supplier_id = p_supplier and m.article_ref = btrim(p_code) and m.active limit 1;
$fn$;
revoke execute on function public.interworkspace_buyer_item(uuid, uuid, text) from public, anon, authenticated;

-- What a line names: its text, its unit and its article code. An item the buyer made from a line is the line's for as long as a
-- newer version names the same, whatever its price and quantity.
create or replace function public.interworkspace_line_names(p_line jsonb)
returns jsonb language sql immutable set search_path = '' as $fn$
  select jsonb_strip_nulls(jsonb_build_object('description', p_line -> 'description', 'unit', p_line -> 'unit', 'article_code', p_line -> 'article_code'));
$fn$;
revoke execute on function public.interworkspace_line_names(jsonb) from public, anon, authenticated;

-- The text of a line at the receiver: a unit that business does not know, or cannot convert for the item, stands in it.
create or replace function public.interworkspace_line_text(p_line jsonb, p_unit_known boolean)
returns text language sql immutable set search_path = '' as $fn$
  select btrim(case when p_unit_known then p_line ->> 'description' else concat_ws(' · ', p_line ->> 'description', p_line #>> '{unit,label}') end);
$fn$;
revoke execute on function public.interworkspace_line_text(jsonb, boolean) from public, anon, authenticated;

-- The buyer's item of a line: the one behind the supplier's article code, else the one made from this line of this order
-- (p_items, the order's own items). No row without either.
create or replace function public.interworkspace_line_item(p_workspace_id uuid, p_supplier uuid, p_items jsonb, p_line jsonb)
returns table (item_id uuid, variant_id uuid) language sql stable security definer set search_path = '' as $fn$
  select f.item_id, f.variant_id from (
    select b.item_id, b.variant_id, 1 as step from public.interworkspace_buyer_item(p_workspace_id, p_supplier, p_line ->> 'article_code') b
    union all
    select s.id, null::uuid, 2 from public.services s
     where s.workspace_id = p_workspace_id and s.id = (p_items #>> array[p_line ->> 'id', 'item_id'])::uuid
       and p_items #> array[p_line ->> 'id', 'names'] = public.interworkspace_line_names(p_line)) f
   order by f.step limit 1;
$fn$;
revoke execute on function public.interworkspace_line_item(uuid, uuid, jsonb, jsonb) from public, anon, authenticated;

-- The seller's item behind an article code: by a code of its own, else by a reference or a barcode of this customer while the
-- business keeps its customers' codes. A code the customer uses for two articles finds neither: nobody is there to choose. No
-- row without one. The one place where the seller looks up a line's item.
create or replace function public.interworkspace_seller_item(p_workspace_id uuid, p_customer uuid, p_code text)
returns table (item_id uuid, variant_id uuid) language sql stable security definer set search_path = '' as $fn$
  with own as (
    select c.item_id, c.variant_id from public.item_codes c where c.workspace_id = p_workspace_id and c.code = btrim(p_code) limit 1
  ), theirs as (
    select distinct c.item_id, c.variant_id from public.customer_item_codes c
      join public.services s on s.id = c.item_id and s.active
      left join public.item_variants x on x.id = c.variant_id
     where c.workspace_id = p_workspace_id and c.customer_id = p_customer and c.active and c.kind in ('reference', 'barcode')
       and c.code = btrim(p_code) and (c.variant_id is null or x.active) and public.customer_item_codes_on(p_workspace_id)
  )
  select o.item_id, o.variant_id from own o
  union all
  select t.item_id, t.variant_id from theirs t where not exists (select 1 from own) and (select count(*) from theirs) = 1;
$fn$;
revoke execute on function public.interworkspace_seller_item(uuid, uuid, text) from public, anon, authenticated;

-- The linked orders of a business for whoever may write its side of them: the terms, the versions with what each changed, the
-- answer, its own documents, and for a side that receives, whether each line's item was found (mapped or unmapped) or the line is
-- a service, which needs none; can_add_items says whether the reader may make items of the unmapped ones. The other business's
-- documents are not named; its id is read by the side that proposed, which names it when it proposes again. An order whose link ended reads as ended and keeps its documents.
create or replace function public.counterparts_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_may record;
begin
  if auth.uid() is null then raise exception 'linked orders are read by whoever writes them' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then raise exception 'linked orders are read in the app, not by an assistant' using errcode = 'DKN01'; end if;
  v_may := public.interworkspace_rights(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
        'id', (x.o).id, 'side', x.side, 'partner_id', case when not x.received then x.partner end, 'partner_name', w.name, 'origin', (x.o).origin, 'received', x.received,
        'state', case when (x.o).state <> 'refused' and not s.stands then 'ended' else (x.o).state end,
        'can_answer', x.received and (x.o).state = 'proposed' and s.stands and public.interworkspace_current(x.o),
        'can_add_items', x.side = 'buyer' and x.received and v_may.adds and (x.o).state in ('proposed', 'linked') and s.stands,
        'sync_state', (x.o).sync_state, 'version', (x.o).version, 'revision', (x.o).document_revision, 'payload', (x.o).payload,
        'reason', (x.o).reason, 'proposed_at', (x.o).proposed_at, 'answered_at', (x.o).answered_at,
        'documents', case x.side when 'seller' then jsonb_strip_nulls(jsonb_build_object('quote', (x.o).quote_id, 'sales_order', (x.o).sales_order_id))
                                 else jsonb_strip_nulls(jsonb_build_object('purchase_order', (x.o).purchase_order_id)) end,
        'versions', (select jsonb_agg(v.e - 'digest' || jsonb_build_object('change', public.interworkspace_terms_change(v.before -> 'payload', v.e -> 'payload')) order by v.i)
           from (select h.e, h.i, lag(h.e) over (order by h.i) as before
                   from jsonb_array_elements((x.o).history || jsonb_build_array(jsonb_build_object('version', (x.o).version, 'revision', (x.o).document_revision,
                     'payload', (x.o).payload, 'proposed_at', (x.o).proposed_at, 'reason', (x.o).reason))) with ordinality h(e, i)) v),
        'lines', case when x.received then (select jsonb_agg(jsonb_build_object('id', l.e -> 'id', 'item_id', f.item_id,
             'item', case when f.item_id is not null then 'mapped' when (l.e ->> 'service')::boolean then 'service' else 'unmapped' end) order by l.i)
           from jsonb_array_elements((x.o).payload -> 'lines') with ordinality l(e, i)
           left join lateral (select b.item_id from public.interworkspace_line_item(p_workspace_id, pl.supplier_id, (x.o).items, l.e) b where x.side = 'buyer'
                              union all select c.item_id from public.interworkspace_seller_item(p_workspace_id, bl.member_id, l.e ->> 'article_code') c where x.side = 'seller') f on true) end)
      order by (x.o).proposed_at desc, (x.o).id)
      from (select o, 'seller' as side, o.origin = 'purchase_order' as received, o.buyer_workspace_id as partner from public.interworkspace_orders o
             where o.workspace_id = p_workspace_id and v_may.sells
            union all
            select o, 'buyer', o.origin <> 'purchase_order', o.workspace_id from public.interworkspace_orders o
             where o.buyer_workspace_id = p_workspace_id and v_may.buys) x
      join public.workspaces w on w.id = x.partner
      left join public.party_links pl on pl.id = (x.o).party_link_id and pl.workspace_id = (x.o).buyer_workspace_id
      left join public.billing_party_links bl on bl.id = (x.o).billing_link_id and bl.workspace_id = (x.o).workspace_id
     cross join lateral (select public.interworkspace_stands(x.o) as stands) s), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.counterparts_v1(uuid) from public, anon;
grant execute on function public.counterparts_v1(uuid) to authenticated;

-- ── the answer on the quote ─────────────────────────────────────────────────────────────────────────────

-- an answer the linked customer gave itself names no one of the business as its recorder
alter table public.customer_quote_decisions alter column recorded_by_member_id drop not null;
alter table public.customer_quote_decisions
  drop constraint customer_quote_decisions_recorded_by_issuer_check,
  drop constraint customer_quote_decisions_source_check,
  add constraint customer_quote_decisions_source_check
    check (source in ('received_outside_app', 'verbal', 'email', 'other', 'linked_business')),
  add constraint customer_quote_decisions_recorder_check
    check (recorded_by_issuer = (source <> 'linked_business') and recorded_by_issuer = (recorded_by_member_id is not null));

-- The answer to a quote, with every check of it: by the issuer who recorded it, or with no recorder by the linked customer
-- itself (linked_business). Only the current sent revision is answered, and only while the offer stands.
create or replace function public.customer_quote_decide(p_workspace_id uuid, p_quote_id uuid, p_revision integer, p_decision text, p_decided_on date,
  p_source text, p_evidence text, p_recorder uuid)
returns jsonb language plpgsql security definer set search_path = 'public' as $fn$
declare
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_today date := public.workspace_today(p_workspace_id);
begin
  if p_decision not in ('accepted', 'declined') then
    raise exception 'unknown decision' using errcode = 'DKQ06', detail = 'decision';
  end if;
  if p_source is null or p_source not in ('received_outside_app', 'verbal', 'email', 'other', 'linked_business')
     or (p_source = 'linked_business') <> (p_recorder is null) then
    raise exception 'the source of the decision is unknown' using errcode = 'DKQ06', detail = 'source';
  end if;
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  if v_q.status <> 'sent' then
    raise exception 'only a sent quote is decided' using errcode = 'DKQ03';
  end if;
  select * into v_rev from public.customer_quote_revisions r
   where r.quote_id = v_q.id and r.revision = p_revision;
  if v_rev.id is null or v_rev.status <> 'sent' or v_rev.superseded_at is not null then
    raise exception 'only the current sent revision is decided' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.customer_quote_revisions r where r.quote_id = v_q.id and r.status = 'draft') then
    raise exception 'an amendment is open: discard it first' using errcode = 'DKQ03';
  end if;
  if p_decided_on is null or p_decided_on > v_today or p_decided_on < v_rev.issued_on then
    raise exception 'the date of the decision is out of range' using errcode = 'DKQ06', detail = 'decided_on';
  end if;
  if p_decision = 'accepted' and p_decided_on > v_rev.valid_until then
    raise exception 'the offer had expired on that date' using errcode = 'DKQ04';
  end if;
  -- and it still holds when the issuer records it: expiry is read on the business's
  -- own clock at recording time, not only against the date that was typed
  if p_decision = 'accepted' and v_today > v_rev.valid_until then
    raise exception 'the offer has expired: it can no longer be accepted' using errcode = 'DKQ04';
  end if;
  insert into public.customer_quote_decisions
    (quote_id, workspace_id, revision_id, decision, decided_on, source, evidence, recorded_by_member_id, recorded_by_issuer)
  values (v_q.id, p_workspace_id, v_rev.id, p_decision, p_decided_on, p_source,
          coalesce(btrim(p_evidence), ''), p_recorder, p_recorder is not null);
  update public.customer_quotes set status = p_decision where id = v_q.id;
  return jsonb_build_object('quote_id', v_q.id, 'decision', p_decision, 'revision', v_rev.revision,
                            'recorded_by_issuer', p_recorder is not null);
end
$fn$;
revoke execute on function public.customer_quote_decide(uuid, uuid, integer, text, date, text, text, uuid) from public, anon, authenticated;

-- The issuer records what the customer answered to a quote.
-- restates 0828
create or replace function public.record_customer_quote_decision_v1(p_workspace_id uuid, p_quote_id uuid, p_revision integer, p_decision text,
  p_decided_on date, p_source text, p_evidence text)
returns jsonb language plpgsql security definer set search_path = 'public' as $fn$
declare
  v_actor public.members;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  return public.customer_quote_decide(p_workspace_id, p_quote_id, p_revision, p_decision, p_decided_on, p_source, p_evidence, v_actor.id);
end
$fn$;
revoke execute on function public.record_customer_quote_decision_v1(uuid, uuid, integer, text, date, text, text) from public, anon;

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- A quote with its revisions, its answer and what was made of it: who recorded the answer is said as it is.
-- restates 1291, with the deposit 1405 put into it: 1 of 47 lines change
create or replace function public.customer_quote_json(q customer_quotes)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
  select jsonb_build_object(
    'quote_id', q.id, 'subject_id', q.subject_member_id, 'reference', q.reference, 'status', q.status,
    -- the deposit that stands on it, null without one
    'deposit', public.quote_deposit_json(q.id),
    -- derived, never stored: an unaccepted offer past its validity on the business clock
    'expired', q.status = 'sent' and not exists (
      select 1 from public.customer_quote_revisions r
       where r.quote_id = q.id and r.status = 'sent' and r.superseded_at is null
         and r.valid_until >= public.workspace_today(q.workspace_id)),
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'issued_on', r.issued_on, 'valid_until', r.valid_until,
        'buyer_reference', r.buyer_reference, 'purchase_order', r.purchase_order, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        -- the goods go to another country than the customer's, while the VAT stays the customer's
        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
        'lines', case when r.status = 'sent' then r.frozen -> 'lines' else r.lines end,
        -- #4996: each line's number by its identity (a sent revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line's price comes from, its list price and the percentage taken off it
        'line_prices', public.document_line_prices(r.lines),
        -- the address of each line that says its own
        'line_addresses', public.document_line_addresses(r.lines),
        -- what a draft still misses, by the names a refusal uses
        'missing', case when r.status = 'draft' then to_jsonb(public.document_lines_missing(r.workspace_id, r.lines)) else '[]'::jsonb end,
        'totals', case when r.status = 'sent' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'sent_at', r.sent_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_quote_revisions r where r.quote_id = q.id), '[]'::jsonb),
    'decision', (select jsonb_build_object(
        'decision', d.decision, 'revision', r.revision, 'decided_on', d.decided_on,
        'source', d.source, 'evidence', d.evidence, 'recorded_at', d.recorded_at,
        'recorded_by_issuer', d.recorded_by_issuer)
      from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = q.id),
    'order', (select jsonb_build_object('order_id', o.id, 'reference', o.reference, 'status', o.status)
      from public.customer_orders o where o.origin_quote_id = q.id),
    'conversion', (select jsonb_build_object('invoice_id', c.invoice_id, 'converted_at', c.converted_at)
      from public.customer_quote_conversions c where c.quote_id = q.id));
$fn$;
revoke execute on function public.customer_quote_json(public.customer_quotes) from public, anon, authenticated;

-- an order placed at a linked business was sent by neither print nor e-mail
alter table public.purchase_orders
  drop constraint purchase_orders_sent_via_check,
  add constraint purchase_orders_sent_via_check check (sent_via in ('print', 'email', 'linked'));

-- ── accept and refuse ───────────────────────────────────────────────────────────────────────────────────

-- A draft purchase order of the terms, made by the caller through the buyer's own save. An item found for a line, by its article
-- code or made from it (p_items), brings its own VAT rate.
create or replace function public.interworkspace_make_purchase_order(p_workspace_id uuid, p_supplier uuid, p_terms jsonb, p_items jsonb, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
begin
  return public.save_purchase_order_v1(p_workspace_id, p_request_id, 0, jsonb_build_object('supplier_id', p_supplier,
    'currency', p_terms ->> 'currency', 'expected_on', p_terms ->> 'wanted_on',
    'lines', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('service_id', f.item_id,
        'description', public.interworkspace_line_text(l.e, k.known),
        'quantity', l.e -> 'quantity', 'unit', case when k.known then l.e #>> '{unit,code}' end, 'unit_price_cents', l.e -> 'unit_price_cents',
        'vat_rate_id', (select r.id from public.services s join public.vat_rates r on r.id = s.vat_rate_id and r.active where s.id = f.item_id))) order by l.i)
      from jsonb_array_elements(p_terms -> 'lines') with ordinality l(e, i)
      left join lateral public.interworkspace_line_item(p_workspace_id, p_supplier, p_items, l.e) f on true
     cross join lateral (select public.unit_is_pickable(p_workspace_id, l.e #>> '{unit,code}', f.item_id)
                            and public.unit_is_convertible(p_workspace_id, f.item_id, l.e #>> '{unit,code}') as known) k)));
end;
$fn$;
revoke execute on function public.interworkspace_make_purchase_order(uuid, uuid, jsonb, jsonb, uuid) from public, anon, authenticated;

-- A draft sales order of the terms, made by the caller through the seller's own save and never confirmed. The price is the one
-- the buyer ordered at; a day already past is left out. An item kept in stock is sold as goods, any other as a service.
create or replace function public.interworkspace_make_sales_order(p_workspace_id uuid, p_customer uuid, p_terms jsonb, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_wanted date := (p_terms ->> 'wanted_on')::date;
begin
  return public.save_customer_order_draft_v1(p_workspace_id, null, null, p_customer, v_today,
    case when v_wanted between v_today and v_today + 366 then v_wanted end, left(p_terms ->> 'reference', 120), '',
    (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line_id', l.e -> 'id',
        'description', left(public.interworkspace_line_text(l.e, k.known), 300),
        'quantity', l.e -> 'quantity', 'unit', case when k.known then l.e -> 'unit' end,
        'unit_price', trim_scale((l.e ->> 'unit_price_cents')::numeric / 100)::text, 'basis', 'net', 'base_quantity', '1',
        'supply', case when s.stockable then 'goods' else coalesce(s.supply_class, 'general') end,
        'item_id', case when s.stockable then s.id end, 'variant_id', case when s.stockable then f.variant_id end,
        'service_id', case when not s.stockable then s.id end,
        'vat_rate_id', (select r.id from public.vat_rates r where r.id = s.vat_rate_id and r.active), 'price_source', 'manual')) order by l.i)
      from jsonb_array_elements(p_terms -> 'lines') with ordinality l(e, i)
      left join lateral public.interworkspace_seller_item(p_workspace_id, p_customer, l.e ->> 'article_code') f on true
      left join public.services s on s.id = f.item_id
     cross join lateral (select public.unit_is_pickable(p_workspace_id, l.e #>> '{unit,code}', f.item_id) as known) k),
    null, null, p_request_id);
end;
$fn$;
revoke execute on function public.interworkspace_make_sales_order(uuid, uuid, jsonb, uuid) from public, anon, authenticated;

-- The row of a proposal that this business received, held to the end, for whoever writes its side: the buyer's of a quote or a
-- sales order, the seller's of a purchase order. The caller's right comes first, then the pair's lock, then the row.
create or replace function public.interworkspace_received(p_workspace_id uuid, p_id uuid, out me uuid, out found_order public.interworkspace_orders)
language plpgsql security definer set search_path = '' as $fn$
begin
  perform public.interworkspace_writer(p_workspace_id);
  select * into found_order from public.interworkspace_orders o
   where o.id = p_id and p_workspace_id = case when o.origin = 'purchase_order' then o.workspace_id else o.buyer_workspace_id end;
  if found_order.id is null then raise exception 'unknown proposal' using errcode = 'DKQ01'; end if;
  me := case when found_order.origin = 'purchase_order' then (public.customer_order_actor(p_workspace_id)).id
             else public.purchase_order_actor(p_workspace_id) end;
  perform public.business_link_pair_lock(found_order.workspace_id, found_order.buyer_workspace_id);
  select * into found_order from public.interworkspace_orders o where o.id = p_id for update;
end;
$fn$;
revoke execute on function public.interworkspace_received(uuid, uuid) from public, anon, authenticated;

-- Accepts the version that was read: makes the receiver's document and joins the two, in one transaction. Of a quote: the
-- purchase order, ordered, and the answer on the quote; the seller makes its sales order from the quote as ever. Of a purchase
-- order: a draft sales order. Of a sales order: a draft purchase order. Once accepted, the same answer comes back.
create or replace function public.accept_counterpart_v1(p_workspace_id uuid, p_id uuid, p_version integer, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_got record;
  v_row public.interworkspace_orders;
  v_pair record;
  v_made uuid;
  v_kind text;
begin
  if auth.uid() is null then raise exception 'a proposal is answered by whoever writes such orders' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then
    raise exception 'a proposal is answered in the app by whoever writes such orders' using errcode = 'DKN01';
  end if;
  v_got := public.interworkspace_received(p_workspace_id, p_id);
  v_row := v_got.found_order;
  v_kind := case when v_row.origin = 'purchase_order' then 'sales_order' else 'purchase_order' end;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
  if v_row.state = 'linked' and v_row.version = p_version then
    return jsonb_build_object('id', v_row.id, 'state', 'linked', 'version', v_row.version, 'kind', v_kind,
      'document_id', case v_kind when 'sales_order' then v_row.sales_order_id else v_row.purchase_order_id end);
  end if;
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  if v_row.state in ('linked', 'refused') then raise exception 'the proposal was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(v_row) then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  -- the customer and the supplier are those of the row's own two links, never of another link of the same businesses
  select * into v_pair from public.interworkspace_pair(v_row.workspace_id, v_row.buyer_workspace_id, v_row.origin = 'quote',
    (select l.member_id from public.billing_party_links l where l.id = v_row.billing_link_id),
    (select l.supplier_id from public.party_links l where l.id = v_row.party_link_id));
  if v_pair.billing_link_id <> v_row.billing_link_id or v_pair.party_link_id <> v_row.party_link_id then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  -- the document itself is held before it is judged, so that a revision or a cancellation comes before this or after it
  if v_row.origin = 'quote' then perform 1 from public.customer_quotes q where q.id = v_row.quote_id for update;
  elsif v_row.origin = 'sales_order' then perform 1 from public.customer_orders o where o.id = v_row.sales_order_id for update;
  else perform 1 from public.purchase_orders o where o.id = v_row.purchase_order_id for update; end if;
  if v_row.version is distinct from p_version or not public.interworkspace_current(v_row) then
    raise exception 'the proposal changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if exists (select 1 from public.workspaces w where w.id = p_workspace_id and w.currency_code is distinct from v_row.payload ->> 'currency') then
    raise exception 'the two businesses do not use the same currency' using errcode = 'DKQ19', detail = 'currency';
  end if;

  if v_kind = 'sales_order' then
    v_made := (public.interworkspace_make_sales_order(p_workspace_id, v_pair.member_id, v_row.payload, p_request_id) ->> 'order_id')::uuid;
  else
    if v_row.origin = 'quote' then
      perform public.customer_quote_decide(v_row.workspace_id, v_row.quote_id, v_row.document_revision, 'accepted',
        public.workspace_today(v_row.workspace_id), 'linked_business', '', null);
    end if;
    v_made := (public.interworkspace_make_purchase_order(p_workspace_id, v_pair.supplier_id, v_row.payload, v_row.items, p_request_id) ->> 'id')::uuid;
    if v_row.origin = 'quote' then
      update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'linked', revision = revision + 1 where id = v_made;
    end if;
    if (select sum(round(l.quantity * l.unit_price_cents)) from public.purchase_order_lines l where l.order_id = v_made)
       is distinct from (v_row.payload ->> 'net_cents')::numeric then
      raise exception 'the order does not give the total of the terms' using errcode = 'DKQ19', detail = 'document';
    end if;
  end if;
  update public.interworkspace_orders set state = 'linked', answered_by = v_got.me, answered_at = now(), answered_request_id = p_request_id,
    sales_order_id = case v_kind when 'sales_order' then v_made else sales_order_id end,
    purchase_order_id = case v_kind when 'purchase_order' then v_made else purchase_order_id end
   where id = v_row.id;
  return jsonb_build_object('id', v_row.id, 'state', 'linked', 'version', v_row.version, 'kind', v_kind, 'document_id', v_made);
end;
$fn$;
revoke execute on function public.accept_counterpart_v1(uuid, uuid, integer, uuid) from public, anon;
grant execute on function public.accept_counterpart_v1(uuid, uuid, integer, uuid) to authenticated;

-- Sends the version that was read back with a reason. The proposer's document stays as it is: a quote stays sent, with no answer
-- recorded on it, and may be revised and proposed again.
create or replace function public.refuse_counterpart_v1(p_workspace_id uuid, p_id uuid, p_version integer, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_got record;
  v_row public.interworkspace_orders;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if auth.uid() is null then raise exception 'a proposal is answered by whoever writes such orders' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then
    raise exception 'a proposal is answered in the app by whoever writes such orders' using errcode = 'DKN01';
  end if;
  v_got := public.interworkspace_received(p_workspace_id, p_id);
  v_row := v_got.found_order;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
  if char_length(v_reason) not between 1 and 500 then
    raise exception 'sending a proposal back needs a reason' using errcode = 'DKQ06', detail = 'reason';
  end if;
  if v_row.version is distinct from p_version then
    raise exception 'the proposal changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if v_row.state = 'refused' and v_row.answered_request_id = p_request_id then
    return jsonb_build_object('id', v_row.id, 'state', 'refused', 'version', v_row.version);
  end if;
  if v_row.state in ('linked', 'refused') then raise exception 'the proposal was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(v_row) then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  update public.interworkspace_orders set state = 'refused', reason = v_reason, answered_by = v_got.me, answered_at = now(),
    answered_request_id = p_request_id where id = v_row.id;
  return jsonb_build_object('id', v_row.id, 'state', 'refused', 'version', v_row.version);
end;
$fn$;
revoke execute on function public.refuse_counterpart_v1(uuid, uuid, integer, text, uuid) from public, anon;
grant execute on function public.refuse_counterpart_v1(uuid, uuid, integer, text, uuid) to authenticated;

-- Makes an item of the buyer from a line of a proposal it received that names none: the item with its name and unit, not for sale
-- until it has a sales price, and with an article code the supplier's article at the net price. The existing save functions
-- write both, each with its own right. Asked again it answers the item that is there: the order's row is the lock.
--   order_line: named, the buyer's draft names the item now; changed, that draft has no such line any more; as_sent, the order is
--               sent and keeps its line; none, there is no order yet and accepting names the item.
--   next_order: mapped, the article code finds the item from now on; unmapped, the line has no code to find it by.
create or replace function public.add_counterpart_item_v1(p_workspace_id uuid, p_id uuid, p_version integer, p_line_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_row public.interworkspace_orders;
  v_supplier uuid;
  v_line jsonb;
  v_no int;
  v_code text;
  v_unit text;
  v_known boolean;
  v_text text;
  v_item uuid;
  v_made jsonb;
  v_order public.purchase_orders;
  v_said text := 'none';
  v_line_id uuid;
begin
  if auth.uid() is null then raise exception 'items are added by whoever purchases' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then raise exception 'items are added in the app by whoever purchases' using errcode = 'DKN01'; end if;
  v_row := (public.interworkspace_received(p_workspace_id, p_id)).found_order;
  if v_row.origin = 'purchase_order' then raise exception 'unknown proposal' using errcode = 'DKQ01'; end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  if v_row.version is distinct from p_version then
    raise exception 'the proposal changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if v_row.state = 'refused' then raise exception 'the proposal was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(v_row) then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  select l.e, l.i into v_line, v_no from jsonb_array_elements(v_row.payload -> 'lines') with ordinality l(e, i) where l.e ->> 'id' = p_line_id::text;
  if v_line is null then raise exception 'unknown line' using errcode = 'DKQ01'; end if;
  select l.supplier_id into v_supplier from public.party_links l where l.id = v_row.party_link_id;
  v_code := nullif(btrim(v_line ->> 'article_code'), '');
  v_unit := nullif(btrim(v_line #>> '{unit,code}'), '');
  v_known := public.unit_is_pickable(p_workspace_id, v_unit);
  v_text := public.interworkspace_line_text(v_line, v_known);

  select f.item_id into v_item from public.interworkspace_line_item(p_workspace_id, v_supplier, v_row.items, v_line) f;
  if v_item is null then
    if (v_line ->> 'service')::boolean then raise exception 'a service needs no item' using errcode = 'DKQ21', detail = 'service'; end if;
    v_made := public.create_stock_item_v1(p_workspace_id, md5(p_request_id::text || ':item')::uuid,
      jsonb_build_object('name', v_text, 'inventory_unit', case when v_known and v_unit is not null then v_unit else 'piece' end));
    v_item := (v_made ->> 'item_id')::uuid;
    perform public.save_stock_item_v1(p_workspace_id, v_item, (v_made ->> 'revision')::int, md5(p_request_id::text || ':offer')::uuid, '{"sellable": false}');
    if v_code is not null then
      perform public.save_supplier_item_mapping_v1(p_workspace_id, null, null, md5(p_request_id::text || ':article')::uuid,
        jsonb_build_object('supplier_id', v_supplier, 'item_id', v_item, 'article_ref', v_code, 'net_price_cents', v_line -> 'unit_price_cents',
          'price_currency', v_row.payload -> 'currency'));
    end if;
    update public.interworkspace_orders o set items = o.items || jsonb_build_object(p_line_id::text,
      jsonb_build_object('item_id', v_item, 'names', public.interworkspace_line_names(v_line))) where o.id = v_row.id;
  end if;

  if v_row.purchase_order_id is not null then
    select * into v_order from public.purchase_orders o where o.id = v_row.purchase_order_id for update;
    v_said := case when v_order.state <> 'draft' then 'as_sent'
                   when exists (select 1 from public.purchase_order_lines l where l.order_id = v_order.id and l.service_id = v_item) then 'named'
                   else 'changed' end;
    if v_said = 'changed' then
      -- the line as it was made and not written anew since, at its own place first
      select l.id into v_line_id from public.purchase_order_lines l
       where l.order_id = v_order.id and l.service_id is null and l.description = left(v_text, 500)
         and public.unit_is_convertible(p_workspace_id, v_item, l.unit) order by (l.line_no = v_no) desc, l.line_no limit 1;
      if v_line_id is not null then
        perform public.purchase_order_no_send_in_flight(v_order.id);
        update public.purchase_order_lines set service_id = v_item where id = v_line_id;
        -- a form that is open on the draft hears that it changed, rather than saving its line without the item
        update public.purchase_orders set revision = revision + 1 where id = v_order.id;
        v_said := 'named';
      end if;
    end if;
  end if;
  return jsonb_build_object('id', v_row.id, 'version', v_row.version, 'item_id', v_item, 'created', v_made is not null,
    'order_line', v_said, 'next_order', case when v_code is null then 'unmapped' else 'mapped' end);
end;
$fn$;
revoke execute on function public.add_counterpart_item_v1(uuid, uuid, integer, uuid, uuid) from public, anon;
grant execute on function public.add_counterpart_item_v1(uuid, uuid, integer, uuid, uuid) to authenticated;

-- The sales order made from an accepted quote becomes the seller's document of its linked order.
create or replace function public.interworkspace_take_sales_order()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  update public.interworkspace_orders set sales_order_id = new.id
   where workspace_id = new.workspace_id and quote_id = new.origin_quote_id and state = 'linked' and sales_order_id is null;
  return null;
end;
$fn$;
revoke execute on function public.interworkspace_take_sales_order() from public, anon, authenticated;
create trigger customer_orders_interworkspace after insert on public.customer_orders
  for each row when (new.origin_quote_id is not null) execute function public.interworkspace_take_sales_order();

-- ── what waits ──────────────────────────────────────────────────────────────────────────────────────────

-- the proposals a business may answer, for whoever may answer them; a business without the feature reads as before
do $do$
declare v_def text := pg_get_functiondef('public.my_waiting_v1()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, E'  v_invoices jsonb;\n', E'  v_invoices jsonb;\n  v_orders jsonb;\n');
  v_def := pg_temp.anchor_replace(v_def, E'  -- the rights decide here, once per business', $new$  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_orders
      from (select me.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(o.proposed_at)) as said
              from public.members me
              cross join lateral public.interworkspace_rights(me.workspace_id) r
              join public.interworkspace_orders o on o.state = 'proposed'
                   and (r.sells and o.workspace_id = me.workspace_id and o.origin = 'purchase_order'
                        or r.buys and o.buyer_workspace_id = me.workspace_id and o.origin <> 'purchase_order')
                   and public.interworkspace_stands(o) and public.interworkspace_current(o)
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_orders := null;
  end;

  -- the rights decide here, once per business$new$);
  v_def := pg_temp.anchor_replace(v_def, 'einvoice_inbox_rights(me.workspace_id) r) as invoices',
    E'einvoice_inbox_rights(me.workspace_id) r) as invoices,\n             (select r.sells or r.buys from public.interworkspace_rights(me.workspace_id) r) as orders');
  v_def := pg_temp.anchor_replace(v_def, '(4, ''invoices'', b.invoices, v_invoices)', '(4, ''invoices'', b.invoices, v_invoices), (5, ''orders'', b.orders, v_orders)');
  v_def := pg_temp.anchor_replace(v_def, '(''invoices'', b.invoices, v_invoices)) k(kind', '(''invoices'', b.invoices, v_invoices), (''orders'', b.orders, v_orders)) k(kind');
  if v_def is null then raise exception 'my_waiting_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('interWorkspaceOrders', null, false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.interWorkspaceOrders', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","process":"billingPayments"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin template association_fr names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the addition orders lists interWorkspaceOrders (dart run tool/build_setup_steps.dart)
-- restates 1407
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","meetingRooms","parking","externalRooms","spaceRental"],"ends":["guestParticipation"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges","customerItemCodes","interWorkspaceOrders"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule","projectTime"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1409);
