-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table, two empty columns, new functions and new keys in what the orders answer; an app of the last release shows a
-- linked order as before and says nothing about the shipment)
--
-- What the seller ships of an order that two linked businesses share, told to the buyer. Nothing of it is answered, and nothing of
-- it is a receipt.
--
--   * The day the seller ships stands beside the day the buyer wants, on the purchase order and on its lines (seller_ships_on).
--     The day wanted, the revision and how the two documents stand to each other do not move.
--   * interworkspace_deliveries keeps, on the buyer's side, what left for the order: the day, a number of its own within the
--     order, the quantity per line of the purchase order, the carrier and the tracking code. No address, person, note, lot,
--     serial number, warehouse or cost. A line without a match is counted, not named.
--   * interworkspace_tell_shipment is the one place that tells: always all that stands now, so telling twice has one effect, and
--     an order joined, amended, sent or switched on again later takes what stands then.
--   * Nothing is told while the link has ended, the function is off at either side, or one of the two documents is a draft; nor
--     to a purchase order that is cancelled or closed. What was told stays.
--   * Locks: the pair, their order, the sales order, the purchase order, as in 1436 and 1437. Every command that tells takes the
--     pair before anything else, and telling itself never waits for a pair.
--
-- No bill, invoice, posting, payment, stock movement or received quantity arises here.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── what is kept ────────────────────────────────────────────────────────────────────────────────────────

-- audience: all row readers (whoever reads the purchase order reads when its goods leave)
alter table public.purchase_orders add column seller_ships_on date;
alter table public.purchase_order_lines add column seller_ships_on date;
comment on column public.purchase_orders.seller_ships_on is
  'The day the linked seller says it ships the order. Told by the seller, never typed here; expected_on stays the day the buyer wants.';
comment on column public.purchase_order_lines.seller_ships_on is
  'The day the linked seller says it ships this line. Told by the seller, never typed here.';

create table public.interworkspace_deliveries (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  order_id uuid not null references public.interworkspace_orders(id) on delete cascade,
  delivery_id uuid not null,
  number integer not null check (number >= 1),
  delivered_on date not null,
  lines jsonb not null default '[]' check (jsonb_typeof(lines) = 'array'),
  left_out integer not null default 0 check (left_out >= 0),
  carrier_name text check (char_length(carrier_name) between 1 and 80),
  tracking_code text check (char_length(tracking_code) between 1 and 64),
  unique (order_id, delivery_id),
  unique (order_id, number)
);
select public.ensure_system_columns('interworkspace_deliveries');
select public.ensure_table_guards('public.interworkspace_deliveries', array['managePurchases']);
-- read through counterparts_v1 alone, which leaves out the seller's own id of the delivery
revoke all on public.interworkspace_deliveries from public, anon, authenticated;
create index interworkspace_deliveries_workspace_idx on public.interworkspace_deliveries (workspace_id);

comment on table public.interworkspace_deliveries is
  'What the seller of an order of two linked businesses says it delivered. workspace_id is the buyer, who keeps it when the link ends. Never a receipt. Written and read through functions alone.';
comment on column public.interworkspace_deliveries.delivery_id is 'The seller''s own delivery, to recognise it when it is told again. Shown to nobody.';
comment on column public.interworkspace_deliveries.number is 'The place of the delivery among those told of this order, from one.';
comment on column public.interworkspace_deliveries.lines is 'Per line of the purchase order: line (its id), quantity, and taken_back where goods came back to the seller.';
comment on column public.interworkspace_deliveries.left_out is 'How many lines of the delivery belong to no line of the purchase order.';

-- ── holding the pair ────────────────────────────────────────────────────────────────────────────────────

-- The orders of linked businesses a seller's document belongs to: the order or quote itself, or the ones behind an invoice.
create or replace function public.interworkspace_orders_of(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns setof uuid language sql stable security definer set search_path = '' as $fn$
  select o.id from public.interworkspace_orders o
   where o.workspace_id = p_workspace_id and o.state in ('proposed', 'linked')
     and exists (select 1 from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
                  where c.kind = 'order' and c.id = o.sales_order_id or c.kind = 'quote' and c.id = o.quote_id);
$fn$;
revoke execute on function public.interworkspace_orders_of(uuid, text, uuid) from public, anon, authenticated;

-- The orders of linked businesses whose deliveries took these stock movements, or took what these movements brought back.
create or replace function public.interworkspace_orders_moved(p_workspace_id uuid, p_movements uuid[])
returns setof uuid language sql stable security definer set search_path = '' as $fn$
  select distinct x from public.goods_delivery_movements gm
    join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
   cross join lateral public.interworkspace_orders_of(d.workspace_id, d.source_kind, d.source_id) x
   where gm.workspace_id = p_workspace_id
     and gm.movement_id in (select unnest(p_movements) union
       select r.source_movement_id from public.stock_reversals r where r.workspace_id = p_workspace_id and r.movement_id = any (p_movements));
$fn$;
revoke execute on function public.interworkspace_orders_moved(uuid, uuid[]) from public, anon, authenticated;

-- Holds the pairs of these orders, before a command holds anything of its own. The pairs come in one order for every command, so
-- two that need several of them take turns. Only the pair is held and not the row of the order: making a sales order of a quote
-- writes that row while it holds the quote.
create or replace function public.interworkspace_hold_orders(p_ids uuid[])
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_pair record;
begin
  for v_pair in select distinct least(o.workspace_id, o.buyer_workspace_id) as a, greatest(o.workspace_id, o.buyer_workspace_id) as b
      from public.interworkspace_orders o where o.id = any (p_ids) order by 1, 2 loop
    perform public.business_link_pair_lock(v_pair.a, v_pair.b);
  end loop;
end;
$fn$;
revoke execute on function public.interworkspace_hold_orders(uuid[]) from public, anon, authenticated;

-- Holds the pair of a seller's quote, order or invoice; nothing for a document no linked business shares.
create or replace function public.interworkspace_hold_source(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns void language sql security definer set search_path = '' as $fn$
  select public.interworkspace_hold_orders(array(select public.interworkspace_orders_of(p_workspace_id, p_source_kind, p_source_id)));
$fn$;
revoke execute on function public.interworkspace_hold_source(uuid, text, uuid) from public, anon, authenticated;

-- Whether this transaction holds the pair, or can have it without waiting: the key is that of business_link_pair_lock.
create or replace function public.interworkspace_pair_held(p_a uuid, p_b uuid)
returns boolean language sql security definer set search_path = '' as $fn$
  select pg_try_advisory_xact_lock(hashtextextended('business-link:' || least(p_a, p_b) || greatest(p_a, p_b), 1353));
$fn$;
revoke execute on function public.interworkspace_pair_held(uuid, uuid) from public, anon, authenticated;

-- ── telling ─────────────────────────────────────────────────────────────────────────────────────────────

-- How much of a delivered line came back to the seller, in the line's unit: by a return, a correction, a credit note or a void.
-- A line made of several items came back as far as each of them did. What a return brought back by mistake counts as gone again.
create or replace function public.goods_delivery_line_back(p_line public.goods_delivery_lines)
returns numeric language sql stable security definer set search_path = '' as $fn$
  select round(p_line.quantity * coalesce(min(g.back / g.gone), 0), 6)
    from (select sum(m.quantity) as gone, sum(b.back) as back
            from public.goods_delivery_movements gm
            join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
           cross join lateral (
             select coalesce(sum(r.quantity - coalesce((select sum(c.quantity) from public.stock_reversals c
                      where c.workspace_id = r.workspace_id and c.source_movement_id = r.movement_id), 0)), 0) as back
               from public.stock_reversals r where r.workspace_id = m.workspace_id and r.source_movement_id = m.id) b
           where gm.workspace_id = p_line.workspace_id and gm.delivery_line_id = p_line.id
           group by m.item_id, m.variant_id) g;
$fn$;
revoke execute on function public.goods_delivery_line_back(public.goods_delivery_lines) from public, anon, authenticated;

-- The seller's lines as they stand, by id, words and unit: those of its confirmed order, or of the accepted quote while no order
-- was made of it. Null while the seller has only a draft. No price is asked for, so a line without one in whole cents ships too.
create or replace function public.interworkspace_shipped_lines(p_order public.interworkspace_orders)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select case when p_order.sales_order_id is null then case when p_order.origin = 'quote' then p_order.payload -> 'lines' end
    else (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', e -> 'line_id', 'description', e -> 'description',
              'unit', case when jsonb_typeof(e -> 'unit') = 'object' then jsonb_build_object('code', e #> '{unit,code}', 'label', e #> '{unit,label}') end)) order by i)
            from public.customer_order_revisions r cross join lateral jsonb_array_elements(r.lines) with ordinality x(e, i)
           where r.order_id = p_order.sales_order_id and r.status = 'confirmed' and r.superseded_at is null) end;
$fn$;
revoke execute on function public.interworkspace_shipped_lines(public.interworkspace_orders) from public, anon, authenticated;

-- Tells the buyer what the seller ships of an order now: its days and its deliveries, all of them, so that the same telling twice
-- has one effect and a later one makes good what an earlier one could not say. It refuses nothing: where nothing is told it
-- returns, and the seller's command goes through. It never waits for the pair: whoever tells holds it since before its own
-- document, and where that could not be, another command of the pair is at work and the next telling says it all.
create or replace function public.interworkspace_tell_shipment(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  o public.interworkspace_orders;
  v_order public.purchase_orders;
  v_sale jsonb;
  v_pairs jsonb;
  v_day date;
  v_days jsonb;
  v_lines jsonb;
  v_left integer;
  d record;
begin
  select * into o from public.interworkspace_orders x where x.id = p_id;
  if o.id is null or not public.interworkspace_tells(o) or not public.interworkspace_pair_held(o.workspace_id, o.buyer_workspace_id) then return; end if;
  select * into v_order from public.purchase_orders p where p.id = o.purchase_order_id;
  if v_order.id is null or v_order.state in ('draft', 'cancelled') or v_order.closed_at is not null then return; end if;
  v_sale := public.interworkspace_shipped_lines(o);
  if v_sale is null then return; end if;
  -- the buyer's line of each line of the seller; a line in another unit is none, for its quantity would say something else
  select coalesce(jsonb_object_agg(x.sale ->> 'id', x.purchase ->> 'id'), '{}') into v_pairs
    from public.interworkspace_paired(o.line_matches, jsonb_build_object('lines', v_sale), public.interworkspace_purchase_terms(v_order)) x
   where x.sale is not null and x.purchase is not null
     and coalesce(x.sale #>> '{unit,code}' = x.purchase #>> '{unit,code}', true);

  -- a cancelled order ships nothing: its days are gone
  select max(s.ship_confirmed_on) filter (where s.line_id = ''),
         coalesce(jsonb_object_agg(v_pairs ->> s.line_id, s.ship_confirmed_on) filter (where v_pairs ? s.line_id), '{}') into v_day, v_days
    from public.customer_order_ship_dates s join public.customer_orders c on c.id = s.order_id and c.status <> 'cancelled'
   where s.order_id = o.sales_order_id and s.ship_confirmed_on is not null;
  if v_order.seller_ships_on is distinct from v_day or exists (select 1 from public.purchase_order_lines l
       where l.order_id = v_order.id and l.seller_ships_on is distinct from (v_days ->> l.id::text)::date) then
    -- the order before its lines, as a receipt takes them; one that was received whole meanwhile takes no day any more
    perform 1 from public.purchase_orders p where p.id = v_order.id and p.state in ('sent', 'partly_received') and p.closed_at is null for update;
    if found then
      update public.purchase_orders p set seller_ships_on = v_day where p.id = v_order.id and p.seller_ships_on is distinct from v_day;
      update public.purchase_order_lines l set seller_ships_on = (v_days ->> l.id::text)::date
       where l.order_id = v_order.id and l.seller_ships_on is distinct from (v_days ->> l.id::text)::date;
    end if;
  end if;

  for d in select g.*, coalesce(g.delivered_on, (g.delivered_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as day
      from public.goods_delivery_chain(o.workspace_id, case when o.sales_order_id is null then 'quote' else 'order' end, coalesce(o.sales_order_id, o.quote_id)) c
      join public.goods_deliveries g on g.workspace_id = o.workspace_id and g.source_kind = c.kind and g.source_id = c.id
      join public.workspaces w on w.id = g.workspace_id
     order by g.delivered_at, g.id loop
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line', v_pairs ->> gl.line_id::text, 'quantity', trim_scale(gl.quantity)::text,
             'taken_back', trim_scale(nullif(public.goods_delivery_line_back(gl), 0))::text)) order by gl.line_id) filter (where v_pairs ? gl.line_id::text), '[]'),
           count(*) filter (where not v_pairs ? gl.line_id::text) into v_lines, v_left
      from public.goods_delivery_lines gl where gl.workspace_id = d.workspace_id and gl.delivery_id = d.id;
    insert into public.interworkspace_deliveries as t (workspace_id, order_id, delivery_id, number, delivered_on, lines, left_out, carrier_name, tracking_code)
    values (o.buyer_workspace_id, o.id, d.id, (select coalesce(max(x.number), 0) + 1 from public.interworkspace_deliveries x where x.order_id = o.id),
      d.day, v_lines, v_left, d.carrier_name, d.tracking_code)
    on conflict (order_id, delivery_id) do update set delivered_on = excluded.delivered_on, lines = excluded.lines, left_out = excluded.left_out,
      carrier_name = excluded.carrier_name, tracking_code = excluded.tracking_code
     where (t.delivered_on, t.lines, t.left_out, t.carrier_name, t.tracking_code)
       is distinct from (excluded.delivered_on, excluded.lines, excluded.left_out, excluded.carrier_name, excluded.tracking_code);
  end loop;
end;
$fn$;
revoke execute on function public.interworkspace_tell_shipment(uuid) from public, anon, authenticated;

-- Tells what stands of every shared order behind a seller's quote, order or invoice.
create or replace function public.interworkspace_tell_source(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_id uuid;
begin
  for v_id in select x from public.interworkspace_orders_of(p_workspace_id, p_source_kind, p_source_id) x order by x loop
    perform public.interworkspace_tell_shipment(v_id);
  end loop;
end;
$fn$;
revoke execute on function public.interworkspace_tell_source(uuid, text, uuid) from public, anon, authenticated;

-- ── when it is told ─────────────────────────────────────────────────────────────────────────────────────

-- An order that was just joined, and one whose documents were just compared after a confirmation, a change, a closing or a
-- cancellation, takes what stands. Every one of these commands ends with writing down how the two stand, with the pair held.
create or replace function public.interworkspace_order_shipment()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  perform public.interworkspace_tell_shipment(new.id);
  return null;
end;
$fn$;
revoke execute on function public.interworkspace_order_shipment() from public, anon, authenticated;
create trigger interworkspace_orders_shipment after update of state, sync_state, line_matches on public.interworkspace_orders
  for each row when (new.state = 'linked') execute function public.interworkspace_order_shipment();

-- A purchase order that leaves its draft takes what the seller said before.
create or replace function public.interworkspace_purchase_sent()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  perform public.interworkspace_tell_shipment(o.id) from public.interworkspace_orders o where o.purchase_order_id = new.id and o.state = 'linked';
  return null;
end;
$fn$;
revoke execute on function public.interworkspace_purchase_sent() from public, anon, authenticated;
create trigger purchase_orders_interworkspace_sent after update of state on public.purchase_orders
  for each row when (old.state = 'draft' and new.state = 'sent') execute function public.interworkspace_purchase_sent();

-- Goods of a delivery that came back to the seller, whichever command brought them.
create or replace function public.interworkspace_goods_back()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  perform public.interworkspace_tell_shipment(x)
     from (select distinct x from (select b.workspace_id, array_agg(b.source_movement_id) as ids from came_back b group by b.workspace_id) w
            cross join lateral public.interworkspace_orders_moved(w.workspace_id, w.ids) x) s;
  return null;
end;
$fn$;
revoke execute on function public.interworkspace_goods_back() from public, anon, authenticated;
create trigger stock_reversals_interworkspace after insert on public.stock_reversals
  referencing new table as came_back for each statement execute function public.interworkspace_goods_back();

-- Switched on again at one side, its shared orders take what stands, where the other side has the function on too.
create or replace function public.interworkspace_switched_on()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  if public.feature_effective_in(old.feature_flags, 'interWorkspaceOrders') is not true and public.feature_effective(new.id, 'interWorkspaceOrders') then
    perform public.interworkspace_tell_shipment(o.id) from public.interworkspace_orders o
     where o.state = 'linked' and new.id in (o.workspace_id, o.buyer_workspace_id);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.interworkspace_switched_on() from public, anon, authenticated;
create trigger workspaces_interworkspace_switched_on after update of feature_flags on public.workspaces
  for each row when (new.feature_flags is distinct from old.feature_flags) execute function public.interworkspace_switched_on();

-- The commands that tell take the pair before they hold anything of their own, and those without a trigger above tell at their
-- end. The day of the order and the sending of a purchase order take the row of the pair's order too, as 1436 does. A switch
-- is written while its business is held, and rows that name a business wait for that: so the pairs come before the business.
do $do$
declare
  v_patch record;
  v_def text;
begin
  for v_patch in select * from (values
      (1, 'deliver_goods_v1(uuid,text,uuid,jsonb,uuid,date,uuid)', '  -- the source, locked: two deliveries of one source take turns',
        '  perform public.interworkspace_hold_source(p_workspace_id, p_source_kind, p_source_id);'),
      (2, 'deliver_goods_v1(uuid,text,uuid,jsonb,uuid,date,uuid)', '  return jsonb_build_object(''delivery_id'', v_delivery, ''replayed'', false, ''delivered_on'', v_day, ''lines'', v_out);',
        '  perform public.interworkspace_tell_source(p_workspace_id, p_source_kind, p_source_id);'),
      (3, 'set_delivery_tracking_v1(uuid,uuid,text,text)', '  select * into v_row from public.goods_deliveries d',
        '  perform public.interworkspace_hold_source(d.workspace_id, d.source_kind, d.source_id) from public.goods_deliveries d where d.id = p_delivery_id and d.workspace_id = p_workspace_id;'),
      (4, 'set_delivery_tracking_v1(uuid,uuid,text,text)', '  return jsonb_build_object(''delivery_id'', v_row.id, ''carrier_name'', v_carrier, ''tracking_code'', v_code);',
        '  perform public.interworkspace_tell_source(p_workspace_id, v_row.source_kind, v_row.source_id);'),
      (5, 'set_order_ship_dates_v1(uuid,uuid,integer,date,jsonb)', '  select * into v_o from public.customer_orders',
        '  perform public.interworkspace_hold(p_workspace_id, p_order_id, null);'),
      (6, 'set_order_ship_dates_v1(uuid,uuid,integer,date,jsonb)', '  return jsonb_build_object(''order_id'', v_o.id, ''ship_dates_version'', v_o.ship_dates_version,',
        '  perform public.interworkspace_tell_source(p_workspace_id, ''order'', v_o.id);'),
      (7, 'stock_return_v1(uuid,uuid,uuid,text,jsonb,timestamptz)', '  perform pg_advisory_xact_lock(hashtextextended(''stock_return:''',
        '  perform public.interworkspace_hold_orders(array(select public.interworkspace_orders_moved(p_workspace_id, v_sources)));'),
      (8, 'invoice_credit_note_lines_core(uuid,uuid,uuid,jsonb,public.members,text,jsonb)', '  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));',
        '  perform public.interworkspace_hold_source(p_workspace_id, ''invoice'', p_invoice_id);'),
      (9, 'invoice_credit_note_whole_core(uuid,uuid,public.members,uuid)', '  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));',
        '  perform public.interworkspace_hold_source(p_workspace_id, ''invoice'', p_invoice_id);'),
      (10, 'mark_purchase_order_sent_v1(uuid,uuid,integer,uuid)', '  select * into v_order from public.purchase_orders',
        '  perform public.interworkspace_hold(p_workspace_id, null, p_order_id);'),
      (11, 'finish_purchase_order_send(uuid,text,text,text)', '  select * into v_send from public.purchase_order_sends where id = p_attempt_id for update;',
        '  perform public.interworkspace_hold(s.workspace_id, null, s.order_id) from public.purchase_order_sends s where s.id = p_attempt_id;'),
      (12, 'resolve_purchase_order_send_v1(uuid,uuid,boolean)', '  select * into v_send from public.purchase_order_sends',
        '  perform public.interworkspace_hold(s.workspace_id, null, s.order_id) from public.purchase_order_sends s where s.id = p_attempt_id and s.workspace_id = p_workspace_id;')
      ) x(n, fn, anchor, before) order by n loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(('public.' || v_patch.fn)::regprocedure), v_patch.anchor, v_patch.before || E'\n' || v_patch.anchor);
    if v_def is null then raise exception '% is not as expected', v_patch.fn using errcode = 'DKQ05'; end if;
    execute v_def;
  end loop;
end $do$;

-- Marks an invoice erroneous; the goods it sold come back to the place they left.
-- with 1043 and 1405
-- restates 0950: 2 of 54 lines change
CREATE OR REPLACE FUNCTION public.void_invoice(p_invoice_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.id is null then
    -- an unknown invoice is answered by the same actor check a foreign one meets, word for word and code for code:
    -- the answer never tells whether an invoice exists (314)
    v_actor := public.issuing_member(null);
  end if;
  v_actor := public.issuing_member(v_invoice.workspace_id);
  -- the pair of an order shared with a linked business comes before everything else that is held
  perform public.interworkspace_hold_source(v_invoice.workspace_id, 'invoice', p_invoice_id);
  perform pg_advisory_xact_lock(hashtext(v_invoice.workspace_id::text));
  select * into v_invoice from public.invoices where id = p_invoice_id for update;
  if exists (select 1 from public.invoice_matches
              where invoice_id = p_invoice_id) then
    raise exception 'invoice is matched' using errcode = 'DKI04';
  end if;
  if v_invoice.settled_by_invoice_id is not null then
    raise exception 'invoice is settled' using errcode = 'DKI04', detail = '{"reason": "settled"}';
  end if;
  if v_invoice.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  -- #4558: a credited invoice is corrected by its credit notes, never marked erroneous beside them. The invoice's row
  -- is taken first, as issuing a credit note takes it: a credit note issued meanwhile is seen once it is committed.
  perform 1 from public.invoices where id = p_invoice_id for update;
  if coalesce(public.deposit_deducted_by(p_invoice_id), public.credit_note_kept_by(v_invoice)) is not null then
    raise exception 'an invoice takes this deposit off' using errcode = 'DKI04', detail = jsonb_build_object('reason', 'deposit_deducted',
      'number', coalesce(public.deposit_deducted_by(p_invoice_id), public.credit_note_kept_by(v_invoice)))::text;
  end if;
  if exists (select 1 from public.invoices c
              where c.workspace_id = v_invoice.workspace_id and c.credit_of_invoice_id = p_invoice_id
                and c.voided_at is null) then
    raise exception 'invoice is credited' using errcode = 'DKI04', detail = '{"reason": "credited"}';
  end if;
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;
  update public.invoices
     set voided_at = now(), voided_by_name = v_actor_name
   where id = p_invoice_id;
  if v_invoice.kind = 'settlement' then
    update public.invoices set settled_by_invoice_id = null
      where settled_by_invoice_id = p_invoice_id;
  end if;
  -- #4433: the goods it sold come back to the place they left
  perform public.invoice_goods_return(v_invoice.workspace_id, v_actor.id, p_invoice_id);
end;
$function$;
revoke execute on function public.void_invoice(uuid) from public, anon;

do $do$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_feature_flags(uuid,jsonb,jsonb)'::regprocedure), '  return public.feature_flags_write(',
    $n$  perform public.interworkspace_hold_orders(array(select o.id from public.interworkspace_orders o where o.state = 'linked' and p_workspace_id in (o.workspace_id, o.buyer_workspace_id)));
  return public.feature_flags_write($n$);
  if v_def is null then raise exception 'set_feature_flags is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- ── reading ─────────────────────────────────────────────────────────────────────────────────────────────

-- What the buyer reads of the shipment of its order: the day the seller says, its deliveries, and per line what was shipped, what
-- of it is on its way and what a receipt proposes. On its way is what was shipped and did not come back, less all that arrived of
-- the line, accepted or rejected, whatever the quantities of a single receipt were; never below zero. A receipt proposes that, but no more than the
-- line has left, and nothing once the order takes no goods. Null while the seller said nothing.
create or replace function public.interworkspace_shipment(p_order public.interworkspace_orders)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  with told as (
    select d.number, d.delivered_on, d.left_out, d.carrier_name, d.tracking_code, l.id, l.line_no,
           (e ->> 'quantity')::numeric as quantity, coalesce((e ->> 'taken_back')::numeric, 0) as back
      from public.interworkspace_deliveries d
      left join lateral jsonb_array_elements(d.lines) e on true
      left join public.purchase_order_lines l on l.order_id = p_order.purchase_order_id and l.id = (e ->> 'line')::uuid
     where d.order_id = p_order.id
  ), per_line as (
    select l.id, l.line_no, l.seller_ships_on, coalesce(t.shipped, 0) as shipped,
           greatest(coalesce(t.shipped, 0) - l.received_quantity - l.rejected_quantity, 0) as on_the_way,
           case when o.state in ('sent', 'partly_received') and o.closed_at is null then greatest(l.quantity - l.received_quantity - l.rejected_quantity, 0) else 0 end as open
      from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
      left join (select x.id, sum(x.quantity - x.back) as shipped from told x where x.id is not null group by x.id) t on t.id = l.id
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
$fn$;
revoke execute on function public.interworkspace_shipment(public.interworkspace_orders) from public, anon, authenticated;

-- The buyer's side of a joined order says it (shipment); the purchase order says the seller's day beside the wanted one; and what
-- is on order for a sales order arrives on the seller's day of the line, else of the order, else on the wanted day.
do $do$
declare
  v_patch record;
  v_def text;
begin
  for v_patch in select * from (values
      (1, 'interworkspace_side(public.interworkspace_orders,text)', '''mine'', jsonb_build_object(''state'', m.state, ''terms'', m.terms), ''theirs'', v_theirs))',
        '''mine'', jsonb_build_object(''state'', m.state, ''terms'', m.terms), ''theirs'', v_theirs,' || E'\n      ' || '''shipment'', case when p_side = ''buyer'' then public.interworkspace_shipment(p_order) end))'),
      (2, 'purchase_order_json(uuid)', '''expected_on'', o.expected_on, ''note'', o.note,', '''expected_on'', o.expected_on, ''seller_ships_on'', o.seller_ships_on, ''note'', o.note,'),
      (3, 'purchase_order_json(uuid)', '''rejected_quantity'', l.rejected_quantity)', '''rejected_quantity'', l.rejected_quantity, ''seller_ships_on'', l.seller_ships_on)'),
      (4, 'order_supply_v1(uuid,uuid)', 'select min(o.expected_on) as expected_on', 'select min(coalesce(l.seller_ships_on, o.seller_ships_on, o.expected_on)) as expected_on')
      ) x(n, fn, old, new) order by n loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(('public.' || v_patch.fn)::regprocedure), v_patch.old, v_patch.new);
    if v_def is null then raise exception '% is not as expected', v_patch.fn using errcode = 'DKQ05'; end if;
    execute v_def;
  end loop;
end $do$;

select public.set_deskilo_schema_version(1439);
