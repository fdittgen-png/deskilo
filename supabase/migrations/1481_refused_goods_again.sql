-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two empty columns, one new table, one new command, new keys in what is answered; an app of the last release says nothing about
-- goods to be sent again, and what is not said is closed, as before)
--
-- Goods a customer refused can be sent again on the order they came from. Whoever takes them back says which it is: they are
-- sent again, or the matter is closed. Sent again means: no credit note, no second invoice, and the quantity is open again on the
-- sales order and, where two linked businesses share the order, on the purchase order. Closed stays as it was.
-- What a linked buyer accepted is not sent again: on such an order goods go again up to what was told as sent less what was accepted.
--
--   * The answer stands on the reversal (stock_reversals.goods_again); null says that nobody was asked, and counts as closed.
--   * What a delivery line still counts for is worked out from the reversals every time: a return that is corrected no longer opens
--     anything. The one thing kept is what a credit note took off the open quantity (goods_again_credited), for no goods move then.
--   * The buyer's line keeps how much of its refused goods comes again (replaced_quantity). Arrived is accepted and refused less that.
--     On a linked order the supplier tells it; on any other the buyer says it itself.
--   * Locks: the pair of linked businesses, the invoice, the sales order, the items, the movements, the purchase order.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── what is kept ────────────────────────────────────────────────────────────────────────────────────────

-- audience: all row readers (whoever reads the returns reads what was said of the goods)
alter table public.stock_reversals add column goods_again boolean
  constraint stock_reversals_goods_again_check check (goods_again is null or kind = 'customer');
comment on column public.stock_reversals.goods_again is
  'What was said when the goods came back: true, they are sent again on the same document; false, the matter is closed; null, nobody was asked, which counts as closed.';
create index stock_reversals_again on public.stock_reversals (workspace_id, source_movement_id) where goods_again;

create table public.goods_again_credited (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  credit_invoice_id uuid not null references public.invoices(id) on delete cascade,
  delivery_line_id uuid not null,
  quantity numeric(18, 6) not null check (quantity > 0),
  unique (credit_invoice_id, delivery_line_id),
  foreign key (workspace_id, delivery_line_id) references public.goods_delivery_lines (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('goods_again_credited');
select public.ensure_table_guards('public.goods_again_credited', array['viewStock', 'manageStock'], null);
create index goods_again_credited_line on public.goods_again_credited (workspace_id, delivery_line_id);
create trigger goods_again_credited_append_only before update or delete on public.goods_again_credited
  for each row execute function public.stock_returns_append_only();
comment on table public.goods_again_credited is
  'Goods that were to be sent again and were credited instead: the credit note, the line of the delivery they had left on, and how much, in the unit of the document. Not counted when the credit note is void.';

-- audience: all row readers (whoever reads the purchase order reads what still comes)
alter table public.purchase_order_lines add column replaced_quantity numeric not null default 0
  constraint purchase_order_lines_replaced_quantity_check
  check (replaced_quantity >= 0 and replaced_quantity <= rejected_quantity and scale(replaced_quantity) <= 6);
comment on column public.purchase_order_lines.replaced_quantity is
  'How much of what was refused is sent again. It is open on the order until it arrives. Told by the linked supplier, or said by the buyer when the order is not linked.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('goods_again_credited', null);
-- END EXPORT TABLE ROWS

-- ── the seller: what goes again ─────────────────────────────────────────────────────────────────────────

-- How much of one sale came back to be sent again, in the unit of the stock; a return that was corrected no longer counts.
create or replace function public.goods_movement_again(p_workspace_id uuid, p_movement_id uuid)
returns numeric language sql stable security definer set search_path = '' as $fn$
  select coalesce(sum(r.quantity - coalesce((select sum(c.quantity) from public.stock_reversals c
           where c.workspace_id = r.workspace_id and c.source_movement_id = r.movement_id), 0)), 0)
    from public.stock_reversals r
   where r.workspace_id = p_workspace_id and r.source_movement_id = p_movement_id and r.goods_again;
$fn$;
revoke execute on function public.goods_movement_again(uuid, uuid) from public, anon, authenticated;

-- The documents behind the source of a delivery: the invoice, and the sales order it belongs to.
create or replace function public.goods_again_documents(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns table (kind text, id uuid) language sql stable security definer set search_path = '' as $fn$
  with orders as (
    select o.id from public.customer_orders o
     where o.workspace_id = p_workspace_id
       and (p_source_kind = 'order' and o.id = p_source_id or p_source_kind = 'quote' and o.origin_quote_id = p_source_id
            or p_source_kind = 'invoice' and o.id in (select i.order_id from public.customer_order_invoicings i
                 where i.workspace_id = p_workspace_id and i.invoice_id = p_source_id))
  )
  select 'order', o.id from orders o
  union select 'invoice', p_source_id where p_source_kind = 'invoice'
  union select 'invoice', i.invoice_id from public.customer_order_invoicings i
   where i.workspace_id = p_workspace_id and i.order_id in (select o.id from orders o)
  union select 'invoice', c.invoice_id from public.customer_quote_conversions c
   where p_source_kind = 'quote' and c.workspace_id = p_workspace_id and c.quote_id = p_source_id;
$fn$;
revoke execute on function public.goods_again_documents(uuid, text, uuid) from public, anon, authenticated;

-- Why nothing more is delivered on a document: its rest is closed, or it is cancelled (its only invoice void counts as that).
-- Null while goods can still go out on it.
create or replace function public.goods_again_closed(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns text language sql stable security definer set search_path = '' as $fn$
  with document as materialized (select d.kind, d.id from public.goods_again_documents(p_workspace_id, p_source_kind, p_source_id) d)
  select case
    when exists (select 1 from public.customer_orders o join document d on d.kind = 'order' and d.id = o.id where o.closed_at is not null) then 'closed'
    when exists (select 1 from public.customer_orders o join document d on d.kind = 'order' and d.id = o.id where o.status = 'cancelled')
      or (select count(*) > 0 and bool_and(i.voided_at is not null) from public.invoices i join document d on d.kind = 'invoice' and d.id = i.id) then 'cancelled' end;
$fn$;
revoke execute on function public.goods_again_closed(uuid, text, uuid) from public, anon, authenticated;

-- How much of a line of a delivery is to be sent again, in the unit of the document. Of an item made of others, as much as came
-- back of every part. What a credit note took off no longer counts, and nothing does once the invoice is void.
create or replace function public.goods_delivery_line_again(p_line public.goods_delivery_lines)
returns numeric language sql stable security definer set search_path = '' as $fn$
  select case when back.quantity = 0
                or (select public.goods_again_closed(d.workspace_id, d.source_kind, d.source_id) from public.goods_deliveries d
                     where d.workspace_id = p_line.workspace_id and d.id = p_line.delivery_id) = 'cancelled' then 0
              else greatest(back.quantity - coalesce((
                     select sum(c.quantity) from public.goods_again_credited c join public.invoices n on n.id = c.credit_invoice_id
                      where c.workspace_id = p_line.workspace_id and c.delivery_line_id = p_line.id and n.voided_at is null), 0), 0) end
    from (select round(p_line.quantity * coalesce(min(g.again / g.gone), 0), 6) as quantity
            from (select sum(m.quantity) as gone, sum(public.goods_movement_again(m.workspace_id, m.id)) as again
                    from public.goods_delivery_movements gm
                    join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
                   where gm.workspace_id = p_line.workspace_id and gm.delivery_line_id = p_line.id
                   group by m.item_id, m.variant_id) g) back;
$fn$;
revoke execute on function public.goods_delivery_line_again(public.goods_delivery_lines) from public, anon, authenticated;

-- Whether whoever takes these goods back is asked if they are sent again: they left on a delivery whose document still takes goods.
create or replace function public.goods_may_go_again(p_workspace_id uuid, p_movement_id uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select public.feature_effective(p_workspace_id, 'goodsDelivery') is true and exists (
    select 1 from public.goods_delivery_movements gm
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
     where gm.workspace_id = p_workspace_id and gm.movement_id = p_movement_id
       and public.goods_again_closed(d.workspace_id, d.source_kind, d.source_id) is null);
$fn$;
revoke execute on function public.goods_may_go_again(uuid, uuid) from public, anon, authenticated;

-- Whether the document names the pieces of the line these goods left on: such a line is sent again whole or not at all.
create or replace function public.goods_again_whole(p_workspace_id uuid, p_movement_id uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select exists (
    select 1 from public.goods_delivery_movements gm
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
     cross join lateral jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, d.source_kind, d.source_id)) x
     where gm.workspace_id = p_workspace_id and gm.movement_id = p_movement_id
       and x #>> '{commercial,line_id}' = gl.line_id::text and jsonb_typeof(x #> '{stock,units}') = 'array');
$fn$;
revoke execute on function public.goods_again_whole(uuid, uuid) from public, anon, authenticated;

-- The buyer's order line that stands behind a line of the seller, and what the buyer accepted of it, where the two share the order and
-- tell each other what left. No row for any other sale: nobody told what was accepted.
create or replace function public.goods_again_accepted(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_line_id uuid)
returns table (order_id uuid, purchase_order_id uuid, purchase_line_id uuid, accepted numeric)
language sql stable security definer set search_path = '' as $fn$
  with linked as materialized (
    select o.id, o as shared, p as purchase from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id
     where o.id = any (array(select x from public.interworkspace_orders_of(p_workspace_id, p_source_kind, p_source_id) x)) and public.interworkspace_tells(o)
     order by o.id limit 1
  )
  select o.id, l.order_id, l.id, l.received_quantity
    from linked o
   cross join lateral public.interworkspace_paired((o.shared).line_matches, jsonb_build_object('lines', public.interworkspace_shipped_lines(o.shared)), public.interworkspace_purchase_terms(o.purchase)) t
    join public.purchase_order_lines l on l.order_id = (o.purchase).id and l.id = (t.purchase ->> 'id')::uuid
   where t.sale ->> 'id' = p_line_id::text and coalesce(t.sale #>> '{unit,code}' = t.purchase #>> '{unit,code}', true)
   limit 1;
$fn$;
revoke execute on function public.goods_again_accepted(uuid, text, uuid, uuid) from public, anon, authenticated;

-- How much more of the goods of one sale may be sent again, in the unit of the stock: what was told as sent on the line less what the
-- buyer accepted of it and less what already came back for that, credited since or not. Below zero once more came back. A line that goes
-- again whole or not at all has no room for a part. Null where no buyer told what it accepted: then all of it may.
create or replace function public.goods_again_room(p_workspace_id uuid, p_movement_id uuid)
returns numeric language sql stable security definer set search_path = '' as $fn$
  with sale as materialized (
    select gl.id, gl.line_id, gl.quantity, d.source_kind, d.source_id, m.item_id, m.variant_id
      from public.goods_delivery_movements gm
      join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
     where gm.workspace_id = p_workspace_id and gm.movement_id = p_movement_id limit 1
  ), part as materialized (
    select s.*, a.order_id, a.purchase_line_id, a.accepted
      from sale s cross join lateral public.goods_again_accepted(p_workspace_id, s.source_kind, s.source_id, s.line_id) a
  ), room as (
    select g.gone, g.again, round((
             (select coalesce(sum((e ->> 'quantity')::numeric), 0) from public.interworkspace_deliveries t cross join lateral jsonb_array_elements(t.lines) e
               where t.order_id = p.order_id and e ->> 'line' = p.purchase_line_id::text)
             - p.accepted
             - (select coalesce(sum(public.goods_delivery_line_again(o) + coalesce((
                         select sum(c.quantity) from public.goods_again_credited c join public.invoices n on n.id = c.credit_invoice_id
                          where c.workspace_id = o.workspace_id and c.delivery_line_id = o.id and n.voided_at is null), 0)), 0)
                  from public.interworkspace_deliveries t join public.goods_delivery_lines o on o.workspace_id = p_workspace_id and o.delivery_id = t.delivery_id
                 where t.order_id = p.order_id and o.line_id = p.line_id and o.id <> p.id)
           ) * g.gone / p.quantity - g.again, 6) as quantity
      from part p cross join lateral (
        select sum(m.quantity) as gone, sum(public.goods_movement_again(m.workspace_id, m.id)) as again
          from public.goods_delivery_movements gm join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
         where gm.workspace_id = p_workspace_id and gm.delivery_line_id = p.id and m.item_id = p.item_id and m.variant_id is not distinct from p.variant_id) g
  )
  select case when r.quantity > 0 and r.quantity < r.gone - r.again and public.goods_again_whole(p_workspace_id, p_movement_id) then 0 else r.quantity end from room r;
$fn$;
revoke execute on function public.goods_again_room(uuid, uuid) from public, anon, authenticated;

-- What the page of a document reads of each line of these deliveries: how much of it came back and is sent again, in the unit of the
-- document, and the movements it left with, from which goods are taken back. Read by whoever reads the deliveries.
create or replace function public.goods_deliveries_back_v1(p_workspace_id uuid, p_delivery_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices' else 'viewFinances' end,
    null, 'not allowed to read the deliveries', null, null);
  return coalesce((select jsonb_agg(jsonb_build_object('delivery_id', gl.delivery_id, 'line_id', gl.line_id,
             'again', trim_scale(public.goods_delivery_line_again(gl))::text,
             'movements', (select coalesce(jsonb_agg(gm.movement_id order by gm.movement_id), '[]') from public.goods_delivery_movements gm
                            where gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id)) order by gl.delivery_id, gl.line_id)
      from public.goods_delivery_lines gl
     where gl.workspace_id = p_workspace_id and gl.delivery_id = any (p_delivery_ids)), '[]');
end;
$fn$;
revoke execute on function public.goods_deliveries_back_v1(uuid, uuid[]) from public, anon;
grant execute on function public.goods_deliveries_back_v1(uuid, uuid[]) to authenticated;
comment on function public.goods_deliveries_back_v1(uuid, uuid[]) is
  'What came back of these deliveries to be sent again, per line, and the movements each line left with.';

-- The sales whose goods the lines of a return open again on their order, or, corrected, close again: those a customer return answers
-- with yes, and those behind a return that was answered with yes and is corrected now.
create or replace function public.goods_again_movements(p_workspace_id uuid, p_kind text, p_lines jsonb)
returns setof uuid language sql stable security definer set search_path = '' as $fn$
  select distinct coalesce(r.source_movement_id, (e ->> 'source_movement_id')::uuid)
    from jsonb_array_elements(p_lines) e
    left join public.stock_reversals r on p_kind = 'correction' and r.workspace_id = p_workspace_id
     and r.movement_id = (e ->> 'source_movement_id')::uuid and r.goods_again
   where r.id is not null or p_kind = 'customer' and e -> 'again' = 'true'::jsonb;
$fn$;
revoke execute on function public.goods_again_movements(uuid, text, jsonb) from public, anon, authenticated;

-- Reads what a return says of its goods, and holds the documents of those to be sent again: the invoices before the orders, each in
-- the order of its id, as a delivery takes them, so that no rest is closed meanwhile. Only a customer return answers, with yes or no.
-- The correction of such a return holds them too, so that it and a cancellation take turns.
create or replace function public.goods_again_hold(p_workspace_id uuid, p_kind text, p_lines jsonb)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_ids uuid[];
  r record;
begin
  for r in select x.o from jsonb_array_elements(p_lines) with ordinality x (e, o)
            where coalesce(jsonb_typeof(x.e -> 'again'), 'null') <> 'null' and (p_kind <> 'customer' or jsonb_typeof(x.e -> 'again') <> 'boolean')
            order by x.o limit 1 loop
    raise exception 'line %: only a customer return says whether the goods are sent again', r.o using errcode = 'DKG07', detail = 'again';
  end loop;
  select array_agg(distinct x.id) into v_ids
    from public.goods_again_movements(p_workspace_id, p_kind, p_lines) s (movement_id)
    join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = s.movement_id
    join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
   cross join lateral public.goods_again_documents(d.workspace_id, d.source_kind, d.source_id) x;
  if v_ids is null then return; end if;
  perform 1 from public.invoices i where i.workspace_id = p_workspace_id and i.id = any (v_ids) order by i.id for update;
  perform 1 from public.customer_orders o where o.workspace_id = p_workspace_id and o.id = any (v_ids) order by o.id for update;
end;
$fn$;
revoke execute on function public.goods_again_hold(uuid, text, jsonb) from public, anon, authenticated;

-- Refuses goods that cannot be sent again: they left on no delivery, their document takes no more goods, the buyer accepted them, or the
-- document names the pieces of the line and only some of them came back, for such a line leaves whole. What the buyer accepted is read with
-- its order held, so that a booking and this return take turns. Refuses as well to correct a return whose goods
-- were to be sent again once the document takes no more goods: they would be with the customer, and nobody would invoice them.
-- Asked when the return is written.
create or replace function public.goods_again_check(p_workspace_id uuid, p_kind text, p_lines jsonb)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  r record;
  g record;
  v_why text;
  v_orders uuid[];
begin
  for r in select distinct on (gl.id) gl as part, gl.id, d.source_kind, d.source_id
             from public.goods_again_movements(p_workspace_id, p_kind, p_lines) s (movement_id)
             left join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = s.movement_id
             left join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
             left join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
            order by gl.id loop
    if r.id is null then
      raise exception 'only goods that left on a delivery are sent again' using errcode = 'DKG18', detail = 'again';
    end if;
    v_why := public.goods_again_closed(p_workspace_id, r.source_kind, r.source_id);
    if v_why is not null then
      raise exception 'nothing more is delivered on this document: its goods are not sent again, nor back with the customer' using errcode = 'DKQ16', detail = v_why;
    end if;
    if p_kind = 'customer' and public.goods_delivery_line_again(r.part) not in (0, (r.part).quantity)
       and exists (select 1 from jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, r.source_kind, r.source_id)) x
                    where x #>> '{commercial,line_id}' = (r.part).line_id::text and jsonb_typeof(x #> '{stock,units}') = 'array') then
      raise exception 'a line whose pieces are named is delivered whole' using errcode = 'DKJ04', detail = (r.part).line_id::text;
    end if;
  end loop;
  if p_kind <> 'customer' then return; end if;
  -- the lines first, then who stands behind each: asked once a line, not once a delivery of the business
  with parts as materialized (
    select distinct d.source_kind, d.source_id, gl.line_id
      from public.goods_again_movements(p_workspace_id, p_kind, p_lines) s (movement_id)
      join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = s.movement_id
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
  )
  select array_agg(distinct a.purchase_order_id) into v_orders
    from parts x cross join lateral public.goods_again_accepted(p_workspace_id, x.source_kind, x.source_id, x.line_id) a;
  perform 1 from public.purchase_orders p where p.id = any (v_orders) order by p.id for update;
  -- how much might have come back instead: what is left now and what this return took of the same goods
  for g in select s.movement_id, public.goods_again_room(p_workspace_id, s.movement_id) as room
             from public.goods_again_movements(p_workspace_id, p_kind, p_lines) s (movement_id) order by s.movement_id loop
    if g.room < 0 then
      raise exception 'the buyer accepted these goods: they are not sent again' using errcode = 'DKQ16', detail = 'accepted,' || (
        select trim_scale(greatest(g.room + sum((e ->> 'quantity')::numeric), 0))
          from public.goods_delivery_movements gm join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
          join public.goods_delivery_movements x on x.workspace_id = gm.workspace_id and x.delivery_line_id = gm.delivery_line_id
          join public.stock_movements y on y.workspace_id = x.workspace_id and y.id = x.movement_id and y.item_id = m.item_id and y.variant_id is not distinct from m.variant_id
          join jsonb_array_elements(p_lines) e on (e ->> 'source_movement_id')::uuid = y.id and e -> 'again' = 'true'::jsonb
         where gm.workspace_id = p_workspace_id and gm.movement_id = g.movement_id);
    end if;
  end loop;
end;
$fn$;
revoke execute on function public.goods_again_check(uuid, text, jsonb) from public, anon, authenticated;

-- Takes a credited line off the goods still to be sent again, before any goods move, and says what the return needs to know of the
-- line, in the unit of the document: credited (taken off now), again (still counted as sent again), gone (all that ever left) and
-- due (what the customer has or still gets). Goods are only credited out of the open quantity as far as the credit reaches.
create or replace function public.goods_again_credit(p_workspace_id uuid, p_invoice_id uuid, p_credit_id uuid, p_line text, p_quantity numeric, p_credited numeric)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_gone numeric;
  v_again numeric;
  v_due numeric;
  v_take numeric := 0;
  v_rest numeric;
  r record;
begin
  select sum(gl.quantity), coalesce(sum(public.goods_delivery_line_again(gl)), 0) into v_gone, v_again
    from public.goods_delivery_lines gl
   where gl.workspace_id = p_workspace_id and gl.id in (
     select gm.delivery_line_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
       join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = sm.movement_id
      where sm.invoice_line_id::text = p_line);
  if v_again = 0 then return '{"credited": 0, "again": 0}'; end if;
  -- open: as much of it as the line still misses at the customer
  v_rest := least(v_again, greatest(p_quantity - (v_gone - v_again), 0));
  v_due := v_gone - v_again + v_rest;
  if v_rest > 0 then
    -- what the credit notes reach, less what came back for good; of an item made of others, the part of which most came back decides
    select round(least(v_rest, greatest(min(least(p_credited / p_quantity, 1) * v_due - (c.back * v_gone / c.sold - v_again)), 0)), 6) into v_take
      from (select sum(m.quantity) as sold, sum((select coalesce(sum(b.quantity), 0) from public.stock_reversals b
                     where b.workspace_id = p_workspace_id and b.source_movement_id = m.id)) as back
              from public.stock_movements m
             where m.workspace_id = p_workspace_id and m.id in (
               select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm where sm.invoice_line_id::text = p_line)
             group by m.item_id, m.variant_id) c;
    v_rest := v_take;
    for r in select gl.id, public.goods_delivery_line_again(gl) as again
               from public.goods_delivery_lines gl join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
              where gl.workspace_id = p_workspace_id and gl.id in (
                select gm.delivery_line_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                  join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = sm.movement_id
                 where sm.invoice_line_id::text = p_line)
              order by d.delivered_at desc, gl.id loop
      exit when v_rest <= 0;
      continue when r.again <= 0;
      insert into public.goods_again_credited (workspace_id, credit_invoice_id, delivery_line_id, quantity)
      values (p_workspace_id, p_credit_id, r.id, least(r.again, v_rest));
      v_rest := v_rest - least(r.again, v_rest);
    end loop;
  end if;
  return jsonb_build_object('credited', v_take, 'again', v_again - v_take, 'gone', v_gone, 'due', v_due);
end;
$fn$;
revoke execute on function public.goods_again_credit(uuid, uuid, uuid, text, numeric, numeric) from public, anon, authenticated;

-- What left for each line of a document and still counts: goods that came back to be sent again are not delivered.
-- restates 1397
create or replace function public.goods_delivered(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(line_id uuid, delivered numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select gl.line_id, sum(gl.quantity - case when exists (
           select 1 from public.goods_delivery_movements gm
             join public.stock_reversals r on r.workspace_id = gm.workspace_id and r.source_movement_id = gm.movement_id
            where gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id and r.goods_again)
         then public.goods_delivery_line_again(gl) else 0 end)
    from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
    join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
   group by gl.line_id
$function$;
revoke execute on function public.goods_delivered(uuid, text, uuid) from public, anon, authenticated;

-- Brings back the goods a credit note credits. What was still to be sent again is taken off the order first, and moves nothing.
-- restates 1424: 13 of 146 lines change
create or replace function public.invoice_credit_goods_return(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid, p_credit_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_credit public.invoices;
  v_invoice public.invoices;
  v_tags boolean := public.feature_effective(p_workspace_id, 'stockTags');
  v_return uuid := md5('invoice_credit_return:' || p_credit_id::text)::uuid;
  v_lines jsonb := '[]'::jsonb;
  v_sources jsonb := '[]'::jsonb;
  v_moved jsonb;
  v_no integer := 0;
  c jsonb;
  m record;
  v_line text;
  v_qty numeric;
  v_credited numeric;
  v_sold numeric;
  v_reversed numeric;
  v_left numeric;
  v_take numeric;
  v_units jsonb;
  v_goods jsonb;
  v_told boolean := false;
  k record;
begin
  select * into v_credit from public.invoices where id = p_credit_id and workspace_id = p_workspace_id;
  select * into v_invoice from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_credit.credit_goods ->> 'to' = 'customer'
     or not exists (select 1 from jsonb_array_elements(v_credit.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  -- the items, then the sales, each in id order: the order a return by the stock door and a void take them in
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select x.item_id from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm))
   order by s.id for update;
  perform 1 from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm)
   order by x.id for update;
  for c in select e from jsonb_array_elements(v_credit.lines) e where e ->> 'supply' = 'goods' loop
    v_line := c #>> '{commercial,credits_line_id}';
    select (l #>> '{commercial,quantity}')::numeric into v_qty
      from jsonb_array_elements(v_invoice.lines) l where l #>> '{commercial,line_id}' = v_line;
    -- what the live credit notes of the invoice credited on this line, this one included
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) into v_credited
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and ci.credit_goods ->> 'to' is distinct from 'customer'
       and cl #>> '{commercial,credits_line_id}' = v_line;
    -- goods that came back to go again: the ones still open are taken off the order first, for they are at nobody's place but ours
    v_goods := public.goods_again_credit(p_workspace_id, p_invoice_id, p_credit_id, v_line, v_qty, v_credited);
    v_told := v_told or (v_goods ->> 'credited')::numeric > 0;
    -- each component of the line comes back by the same share: a plain item is its own only one
    for k in
      select x.item_id, x.variant_id, bool_or(x.composition_id is not null) as composed
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
       group by x.item_id, x.variant_id order by x.item_id, x.variant_id nulls first
    loop
    select coalesce(sum(x.quantity), 0),
           coalesce(sum((select sum(r.quantity) from public.stock_reversals r
                          where r.workspace_id = p_workspace_id and r.source_movement_id = x.id)), 0)
      into v_sold, v_reversed
      from public.stock_movements x
     where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
       and x.item_id = k.item_id and x.variant_id is not distinct from k.variant_id;
    if (v_goods ->> 'again')::numeric > 0 then
      -- goods that came back and were sent again count on neither side: neither as sold twice nor as brought back
      v_reversed := round(v_reversed - v_sold * (v_goods ->> 'again')::numeric / (v_goods ->> 'gone')::numeric, 6);
      v_sold := round(v_sold * (v_goods ->> 'due')::numeric / (v_goods ->> 'gone')::numeric, 6);
    end if;
    v_left := least(v_sold, case when k.composed then round(v_sold * v_credited / v_qty, 6) else v_sold * v_credited / v_qty end) - v_reversed;
    continue when v_left <= 0;
    for m in
      select x.*, x.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                          where r.workspace_id = p_workspace_id and r.source_movement_id = x.id), 0) as still_out
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
         and x.item_id = k.item_id and x.variant_id is not distinct from k.variant_id
       order by x.request_id, x.line_no, x.part
    loop
      exit when v_left <= 0;
      continue when m.still_out <= 0;
      v_take := least(m.still_out, v_left);
      v_units := null;
      if v_tags and exists (select 1 from public.stock_movement_units mu where mu.movement_id = m.id) then
        -- pieces come back whole: the ones of this sale still at the customer, in id order
        v_take := floor(v_take);
        continue when v_take <= 0;
        select jsonb_agg(jsonb_build_object('piece_id', u.unit_id) order by u.unit_id) into v_units
          from (select mu.unit_id from public.stock_movement_units mu
                  join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id
                 where mu.movement_id = m.id and tu.location_id = m.to_location_id
                 order by mu.unit_id limit v_take::integer) u;
        continue when v_units is null;
        v_take := jsonb_array_length(v_units);
      end if;
      v_no := v_no + 1;
      v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
        'from', m.to_location_id, 'to', coalesce((v_credit.credit_goods ->> 'location_id')::uuid, m.from_location_id),
        'quantity', trim_scale(v_take)::text, 'line_no', v_no, 'expired_ack', true,
        'invoice_line_id', c #>> '{commercial,line_id}', 'units', v_units)));
      v_sources := v_sources || jsonb_build_array(jsonb_build_object(
        'line_no', v_no, 'source', m.id, 'quantity', trim_scale(v_take)::text));
      v_left := v_left - v_take;
    end loop;
    end loop;
  end loop;
  if v_told then
    perform public.interworkspace_tell_source(p_workspace_id, 'invoice', p_invoice_id);
  end if;
  if v_no = 0 then
    return 0;
  end if;
  perform set_config('deskilo.invoice_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, p_actor, v_return,
    v_lines, 'return_in', now(), jsonb_build_object('invoice_id', p_credit_id), 'return');
  perform set_config('deskilo.invoice_links', 'off', true);
  -- the credit note's return is recorded as the return it is, so the one bound counts it
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', md5('invoice_credit:' || p_credit_id::text), v_return, p_actor, now(),
          jsonb_build_object('return_id', v_return, 'kind', 'customer', 'invoice_id', p_credit_id,
                             'credit_of_invoice_id', p_invoice_id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
                     'movement_id', mv ->> 'id', 'source_movement_id', s ->> 'source', 'quantity', s ->> 'quantity')
                     order by (s ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) s
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
         'customer', (s ->> 'source')::uuid, (mv ->> 'id')::uuid, (s ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) s
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int;
  return v_no;
end
$function$;
revoke execute on function public.invoice_credit_goods_return(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- ── the buyer: what comes again ─────────────────────────────────────────────────────────────────────────

-- How far the goods of a purchase order arrived. Refused goods count as arrived, unless others are sent for them.
-- restates 1436
create or replace function public.purchase_order_arrival_state(p_order_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when bool_and(l.received_quantity + l.rejected_quantity - l.replaced_quantity >= l.quantity) then 'received'
              when bool_or(l.received_quantity + l.rejected_quantity > 0) then 'partly_received' else 'sent' end
    from public.purchase_order_lines l where l.order_id = p_order_id;
$function$;
revoke execute on function public.purchase_order_arrival_state(uuid) from public, anon, authenticated;

-- What the seller's deliveries say per line of the purchase order: shipped, less what came back; how much of the refused goods it has
-- back and sends again; and how much of what the buyer booked, accepted or refused, went back. Goods taken back can be booked ones only in
-- a parcel that arrived:
--   * a parcel that left after the last booking is none of them, as long as the earlier ones cover what is booked;
--   * a parcel back in part arrived when the bookings reach it, counted over the parcels before it that arrived;
--   * a parcel back whole arrived when what is booked cannot be reached without it, or when as much was refused and the bookings reach it;
--     else it was called back on its way.
-- Whatever is to go again beyond the goods that were never booked was refused, in whichever parcel it came.
create or replace function public.interworkspace_refused_back(p_order public.interworkspace_orders)
returns table (line_id uuid, shipped numeric, refused_back numeric, refused_again numeric, booked_back numeric)
language sql stable security definer set search_path = '' as $fn$
  with told as (
    select l.id, d.number, (e ->> 'quantity')::numeric as quantity, coalesce((e ->> 'taken_back')::numeric, 0) as back, coalesce((e ->> 'again')::numeric, 0) as again,
           l.rejected_quantity, l.received_quantity + l.rejected_quantity as booked,
           coalesce(d.created_datetime <= (select max(r.created_datetime) from public.purchase_order_receipts r
             join public.purchase_order_receipt_lines rl on rl.receipt_id = r.id where rl.order_line_id = l.id), false) as before
      from public.interworkspace_deliveries d
     cross join lateral jsonb_array_elements(d.lines) e
      join public.purchase_order_lines l on l.order_id = p_order.purchase_order_id and l.id = (e ->> 'line')::uuid
     where d.order_id = p_order.id
  ), near as (
    select t.*, t.before or coalesce(sum(t.quantity) filter (where t.before) over (partition by t.id), 0) < t.booked as reached from told t
  ), came as (
    select n.*, n.reached and (n.back < n.quantity or sum(n.quantity) filter (where n.reached) over (partition by n.id) - n.quantity < n.booked
             or n.quantity <= n.rejected_quantity
                and coalesce(sum(n.quantity) filter (where n.reached) over (partition by n.id order by n.number rows between unbounded preceding and 1 preceding), 0) < n.booked) as arrived
      from near n
  ), counted as (
    select c.*, c.booked - coalesce(sum(c.quantity) filter (where c.arrived) over (partition by c.id order by c.number rows between unbounded preceding and 1 preceding), 0) as rest
      from came c
  )
  select c.id, sum(c.quantity - c.back), coalesce(sum(c.back) filter (where c.arrived and c.rest > 0), 0),
         greatest(coalesce(sum(c.again) filter (where c.arrived and c.rest > 0), 0),
                  coalesce(sum(c.again) filter (where c.reached), 0) - greatest(coalesce(sum(c.quantity) filter (where c.reached), 0) - min(c.booked), 0)),
         coalesce(sum(greatest(c.back - greatest(c.quantity - c.rest, 0), 0)) filter (where c.arrived and c.rest > 0), 0)
    from counted c group by c.id;
$fn$;
revoke execute on function public.interworkspace_refused_back(public.interworkspace_orders) from public, anon, authenticated;

-- Writes on the lines of a linked purchase order how much of the refused goods comes again, as the seller's deliveries say now, and
-- opens or completes the order by it. Never below what already arrived in their place; an order that is closed or cancelled stays, and
-- so does one whose seller cancelled: complete it could not follow, and the buyer is asked just that.
create or replace function public.interworkspace_replaced_settle(p_order public.interworkspace_orders)
returns void language plpgsql security definer set search_path = '' as $fn$
begin
  perform 1 from public.purchase_orders p
    where p.id = p_order.purchase_order_id and p.state in ('partly_received', 'received') and p.closed_at is null
      and not exists (select 1 from public.customer_orders s where s.id = p_order.sales_order_id and s.status = 'cancelled') for update of p;
  if not found then return; end if;
  update public.purchase_order_lines l set replaced_quantity = w.replaced
    from (select x.id, greatest(least(x.rejected_quantity, coalesce(b.refused_again, 0)), x.received_quantity + x.rejected_quantity - x.quantity, 0) as replaced
            from public.purchase_order_lines x left join public.interworkspace_refused_back(p_order) b on b.line_id = x.id
           where x.order_id = p_order.purchase_order_id) w
   where l.id = w.id and l.replaced_quantity <> w.replaced;
  if found then
    update public.purchase_orders p set state = public.purchase_order_arrival_state(p.id)
     where p.id = p_order.purchase_order_id and p.state <> public.purchase_order_arrival_state(p.id);
  end if;
end;
$fn$;
revoke execute on function public.interworkspace_replaced_settle(public.interworkspace_orders) from public, anon, authenticated;

-- What the buyer reads of the shipment of its order. On its way is what was shipped and did not come back, less all that arrived of the
-- line; of the goods the buyer booked, those the seller has back are off once. A receipt proposes that, but no more than the line has open.
-- restates 1451
create or replace function public.interworkspace_shipment(p_order interworkspace_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with told as (
    select d.number, d.delivered_on, d.left_out, d.carrier_name, d.tracking_code, l.id, l.line_no,
           (e ->> 'quantity')::numeric as quantity, coalesce((e ->> 'taken_back')::numeric, 0) as back,
           coalesce((e ->> 'again')::numeric, 0) as again
      from public.interworkspace_deliveries d
      left join lateral jsonb_array_elements(d.lines) e on true
      left join public.purchase_order_lines l on l.order_id = p_order.purchase_order_id and l.id = (e ->> 'line')::uuid
     where d.order_id = p_order.id
  ), per_line as (
    select l.id, l.line_no, l.seller_ships_on, coalesce(t.shipped, 0) as shipped,
           greatest(coalesce(t.shipped, 0) - l.received_quantity - l.rejected_quantity
             + greatest(least(l.rejected_quantity, coalesce(t.refused_back, 0)), coalesce(t.booked_back, 0)), 0) as on_the_way,
           case when o.state in ('sent', 'partly_received') and o.closed_at is null then greatest(l.quantity - l.received_quantity - l.rejected_quantity + l.replaced_quantity, 0) else 0 end as open
      from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
      left join public.interworkspace_refused_back(p_order) t on t.line_id = l.id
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
                  'taken_back', trim_scale(nullif(t.back, 0))::text, 'again', trim_scale(nullif(t.again, 0))::text) order by t.line_no) filter (where t.id is not null), '[]')) as said
              from told t group by t.number, t.delivered_on, t.carrier_name, t.tracking_code, t.left_out) g)) end
    from public.purchase_orders o where o.id = p_order.purchase_order_id;
$function$;
revoke execute on function public.interworkspace_shipment(public.interworkspace_orders) from public, anon, authenticated;

-- Books what a delivery of a purchase order brought: accepted, and refused with the reason. The buyer of an order that is not linked may
-- say of the refused goods that others come for them (again).
-- restates 1436: 24 of 116 lines change
create or replace function public.record_purchase_order_receipt_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_received_on date, p_lines jsonb, p_note text, p_request_id uuid)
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
  v_receipt uuid;
  e jsonb;
  v_line public.purchase_order_lines;
  v_qty numeric;
  v_rejected numeric;
  v_reason text;
  v_link public.interworkspace_orders;
  v_replaced numeric;
begin
  v_me := public.purchase_order_actor(p_workspace_id);
  if p_request_id is null or p_received_on is null then
    perform public.refuse('DKG32', '{"reason": "no_request"}', 'a delivery has its day and a request id');
  end if;
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) not between 1 and 200 then
    perform public.refuse('DKG32', '{"reason": "no_lines"}', 'a delivery brings at least one line');
  end if;
  v_digest := md5(p_order_id::text || coalesce(p_revision, 0)::text || p_received_on::text
                  || p_lines::text || coalesce(p_note, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_receipt', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_order from public.purchase_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_order.id is null then perform public.refuse('DKG32', '{"reason": "unknown"}', 'unknown purchase order'); end if;
  if v_order.state not in ('sent', 'partly_received') then
    perform public.refuse('DKG32', jsonb_build_object('state', v_order.state, 'reason', 'not_sent'), 'only a sent order receives its goods');
  end if;
  if v_order.revision <> coalesce(p_revision, -1) then
    raise exception 'stale revision' using errcode = '40001';
  end if;
  if p_received_on > (now() at time zone coalesce(
       (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date then
    perform public.refuse('DKG32', '{"reason": "future"}', 'a delivery is not dated in the future');
  end if;
  -- #4973: each order line once, each quantity at most six decimals: refused before anything is written
  for e in select jsonb_build_object('line_no', (x.value ->> 'line_no')::int)
             from jsonb_array_elements(p_lines) x
            where x.value ->> 'line_no' is not null
            group by (x.value ->> 'line_no')::int having count(*) > 1
            order by (x.value ->> 'line_no')::int limit 1 loop
    perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'duplicate'),
      format('line %s is named twice in one delivery', e ->> 'line_no'));
  end loop;
  for e in select x.value from jsonb_array_elements(p_lines) with ordinality x
            where scale(nullif(x.value ->> 'quantity', '')::numeric) > 6
               or scale(nullif(x.value ->> 'rejected_quantity', '')::numeric) > 6
            order by x.ordinality limit 1 loop
    perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'scale'),
      format('line %s has a quantity with more than six decimals', e ->> 'line_no'));
  end loop;
  -- on a linked order the supplier says what is sent again, once it has the goods back
  select x.* into v_link from public.interworkspace_orders x
   where x.purchase_order_id = v_order.id and x.state = 'linked' and public.interworkspace_tells(x) limit 1;
  if v_link.id is not null and exists (select 1 from jsonb_array_elements(p_lines) x where x.value -> 'again' = 'true'::jsonb) then
    perform public.refuse('DKG32', '{"reason": "linked"}', 'the supplier says itself which refused goods it sends again');
  end if;
  insert into public.purchase_order_receipts (workspace_id, order_id, received_on, note, actor_member_id)
  values (p_workspace_id, v_order.id, p_received_on, left(btrim(coalesce(p_note, '')), 500), v_me)
  returning id into v_receipt;
  for e in select value from jsonb_array_elements(p_lines) loop
    select * into v_line from public.purchase_order_lines
     where order_id = v_order.id and line_no = (e ->> 'line_no')::int for update;
    if v_line.id is null then perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'unknown'), 'unknown order line'); end if;
    -- #4968: what was accepted, and what was rejected with its reason; only the accepted goods are received
    v_qty := coalesce(nullif(e ->> 'quantity', '')::numeric, 0);
    v_rejected := coalesce(nullif(e ->> 'rejected_quantity', '')::numeric, 0);
    v_reason := left(btrim(coalesce(e ->> 'rejection_reason', '')), 300);
    if v_qty < 0 or v_rejected < 0 or v_qty + v_rejected <= 0 then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'quantity'),
        format('line %s is received in a quantity above zero', v_line.line_no));
    end if;
    if v_rejected > 0 and v_reason = '' then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'reason'),
        format('line %s rejects goods without saying why', v_line.line_no));
    end if;
    update public.purchase_order_lines
       set received_quantity = received_quantity + v_qty, rejected_quantity = rejected_quantity + v_rejected
     where id = v_line.id;
    -- the supplier may have said before this booking that the goods refused in it are sent again
    v_replaced := v_line.replaced_quantity;
    if v_link.id is not null then
      select greatest(v_replaced, least(coalesce(b.refused_again, 0), v_line.rejected_quantity + v_rejected)) into v_replaced
        from (select 1) one left join public.interworkspace_refused_back(v_link) b on b.line_id = v_line.id;
    end if;
    if v_line.received_quantity + v_line.rejected_quantity - v_replaced + v_qty + v_rejected > v_line.quantity then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'more_than_ordered',
          'left', v_line.quantity - v_line.received_quantity - v_line.rejected_quantity + v_line.replaced_quantity),
        format('line %s would receive more than was ordered', v_line.line_no));
    end if;
    insert into public.purchase_order_receipt_lines
      (workspace_id, receipt_id, order_line_id, quantity, rejected_quantity, rejection_reason)
    values (p_workspace_id, v_receipt, v_line.id, v_qty, v_rejected, v_reason);
    -- goods arrive before it is known that others come for them: a delivery never brings more than was open
    if v_link.id is null and e -> 'again' = 'true'::jsonb then
      v_replaced := v_replaced + v_rejected;
    end if;
    update public.purchase_order_lines set replaced_quantity = v_replaced where id = v_line.id and replaced_quantity <> v_replaced;
  end loop;
  update public.purchase_orders
     set state = public.purchase_order_arrival_state(v_order.id),
         revision = revision + 1
   where id = v_order.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_receipt', v_digest,
    public.purchase_order_json(v_order.id) || jsonb_build_object('receipt_id', v_receipt));
end;
$function$;
revoke execute on function public.record_purchase_order_receipt_v1(uuid, uuid, integer, date, jsonb, text, uuid) from public, anon;

-- The buyer of an order that is not linked says how much of the refused goods of a line comes again: the figure as it is to stand, so 0
-- takes it back. No more than was refused, and no less than already arrived in their place. Answers the order as it stands then.
create or replace function public.purchase_order_goods_again_v1(p_workspace_id uuid, p_order_id uuid, p_line_no integer, p_quantity numeric, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_digest text := md5(p_order_id::text || ':' || coalesce(p_line_no, 0)::text || ':' || coalesce(trim_scale(p_quantity), -1)::text);
  v_done jsonb;
  v_order public.purchase_orders;
  v_line public.purchase_order_lines;
begin
  perform public.purchase_order_actor(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKG32', '{"reason": "no_request"}', 'a request id is required');
  end if;
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_goods_again', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_order from public.purchase_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id for update;
  if v_order.id is null then
    perform public.refuse('DKG32', '{"reason": "unknown"}', 'unknown purchase order');
  end if;
  if v_order.closed_at is not null then
    perform public.refuse('DKG32', '{"reason": "closed"}', 'the rest of this purchase order is closed');
  end if;
  if v_order.state = 'cancelled' then
    perform public.refuse('DKG32', '{"reason": "cancelled"}', 'nothing more comes on a cancelled purchase order');
  end if;
  if v_order.state = 'draft' then
    perform public.refuse('DKG32', '{"state": "draft", "reason": "not_sent"}', 'only a sent order receives its goods');
  end if;
  if exists (select 1 from public.interworkspace_orders x where x.purchase_order_id = v_order.id and x.state = 'linked' and public.interworkspace_tells(x)) then
    perform public.refuse('DKG32', '{"reason": "linked"}', 'the supplier says itself which refused goods it sends again');
  end if;
  select * into v_line from public.purchase_order_lines l where l.order_id = v_order.id and l.line_no = p_line_no for update;
  if v_line.id is null then
    perform public.refuse('DKX12', jsonb_build_object('line_no', p_line_no, 'problem', 'unknown'), 'unknown order line');
  end if;
  if p_quantity is null or p_quantity < 0 then
    perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'quantity'), 'how much comes again is zero or more');
  end if;
  if scale(p_quantity) > 6 then
    perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'scale'), 'a quantity has at most six decimals');
  end if;
  if p_quantity > v_line.rejected_quantity then
    perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'more_than_refused', 'left', v_line.rejected_quantity),
      'no more comes again than was refused');
  end if;
  if v_line.received_quantity + v_line.rejected_quantity - p_quantity > v_line.quantity then
    perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'came_again',
      'left', v_line.received_quantity + v_line.rejected_quantity - v_line.quantity), 'goods already arrived in the place of the refused ones');
  end if;
  if p_quantity <> v_line.replaced_quantity then
    update public.purchase_order_lines l set replaced_quantity = p_quantity where l.id = v_line.id;
    update public.purchase_orders o set state = public.purchase_order_arrival_state(o.id), revision = o.revision + 1 where o.id = v_order.id;
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_goods_again', v_digest, public.purchase_order_json(v_order.id));
end;
$fn$;
revoke execute on function public.purchase_order_goods_again_v1(uuid, uuid, integer, numeric, uuid) from public, anon;
grant execute on function public.purchase_order_goods_again_v1(uuid, uuid, integer, numeric, uuid) to authenticated;
comment on function public.purchase_order_goods_again_v1(uuid, uuid, integer, numeric, uuid) is
  'Says how much of the refused goods of a purchase order line comes again; the order is open for it until it arrives.';

-- ── the readers with one passage of their own ───────────────────────────────────────────────────────────
do $do$
declare
  v_def text;
  v_patch record;
begin
  for v_patch in select * from (values
      -- the seller tells how much of what it took back it sends again, and the buyer's lines follow
      (1, 'interworkspace_tell_shipment(uuid)', $a$'taken_back', trim_scale(nullif(public.goods_delivery_line_back(gl), 0))::text)) order by gl.line_id)$a$,
          $b$'taken_back', trim_scale(nullif(public.goods_delivery_line_back(gl), 0))::text,
             'again', trim_scale(nullif(public.goods_delivery_line_again(gl), 0))::text)) order by gl.line_id)$b$),
      (2, 'interworkspace_tell_shipment(uuid)', $a$  end loop;
end;$a$, $b$  end loop;
  perform public.interworkspace_replaced_settle(o);
end;$b$),
      -- a line that ever arrived, also one refused in full, stays the line it is, for its receipts name it; its quantity goes down to what
      -- arrived without the refused goods for which others come
      (3, 'interworkspace_line_moves(text,public.purchase_order_lines,public.purchase_order_lines)', 'if v_arrived > 0 and (v_other_thing or p_new.quantity < v_arrived) then',
          'if v_arrived > 0 and (v_other_thing or p_new.quantity < v_arrived - p_old.replaced_quantity) then'),
      (4, 'change_counterpart_v1(uuid,uuid,integer,jsonb,date,uuid)', 'if coalesce(v_line.quantity, 0) < v_line.received_quantity + v_line.rejected_quantity then',
          'if coalesce(v_line.quantity, 0) < v_line.received_quantity + v_line.rejected_quantity - v_line.replaced_quantity
       or coalesce(v_line.quantity, 0) = 0 and v_line.received_quantity + v_line.rejected_quantity > 0 then'),
      (5, 'purchase_order_json(uuid)', $a$'rejected_quantity', l.rejected_quantity,$a$, $b$'rejected_quantity', l.rejected_quantity, 'replaced_quantity', l.replaced_quantity,$b$),
      -- what still comes; a draft refused nothing, so its two readings stay as they are
      (6, 'stock_outlook(uuid)', 'l.quantity - l.received_quantity - l.rejected_quantity as quantity', 'l.quantity - l.received_quantity - l.rejected_quantity + l.replaced_quantity as quantity'),
      (7, 'order_supply_v1(uuid,uuid)', $a$and l.service_id = i.item_id and l.quantity - l.received_quantity - l.rejected_quantity > 0) coming$a$,
          $b$and l.service_id = i.item_id and l.quantity - l.received_quantity - l.rejected_quantity + l.replaced_quantity > 0) coming$b$),
      -- the cost of what the customer keeps or still gets: goods that came back to be sent again count when they leave again
      (8, 'sales_contribution_left(uuid,uuid,uuid)', $a$    select gl.line_id::text as line_id, m.quantity, m.lot_id, m.composition_id, c.kind, c.id, gl.id as part, gl.quantity as sold
      from chain c
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
      join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
      join public.stock_movements m on m.id = gm.movement_id
    union all$a$, $b$    select gl.line_id::text as line_id,
           case when a.again = 0 then m.quantity
                when m.composition_id is not null then m.quantity * (1 - a.again / gl.quantity)
                else round(m.quantity - public.goods_movement_again(m.workspace_id, m.id) * a.again * sum(m.quantity) over (partition by gl.id)
                       / (gl.quantity * nullif(sum(public.goods_movement_again(m.workspace_id, m.id)) over (partition by gl.id), 0)), 6) end as quantity,
           m.lot_id, m.composition_id, c.kind, c.id, gl.id as part, gl.quantity - a.again as sold
      from chain c
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
      join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
      join public.stock_movements m on m.id = gm.movement_id
     cross join lateral (select public.goods_delivery_line_again(gl) as again) a
    union all$b$),
      -- the lots and pieces a document names: those that came back to be sent again are not at the customer
      (9, 'goods_delivery_tracking(uuid,text,uuid)', 'trim_scale(m.quantity)::text end', 'trim_scale(m.quantity - public.goods_movement_again(m.workspace_id, m.id))::text end'),
      (10, 'goods_delivery_tracking(uuid,text,uuid)', 'where m.lot_id is not null or mu.unit_id is not null', $b$where case when mu.unit_id is null then m.lot_id is not null and m.quantity > public.goods_movement_again(m.workspace_id, m.id)
                      else not exists (select 1 from public.stock_reversals r
                             join public.stock_movement_units b on b.movement_id = r.movement_id and b.unit_id = mu.unit_id
                            where r.workspace_id = m.workspace_id and r.source_movement_id = m.id and r.goods_again
                              and not exists (select 1 from public.stock_reversals c
                                     where c.workspace_id = r.workspace_id and c.source_movement_id = r.movement_id)) end$b$),
      -- a return keeps what was said of its goods, once the documents are held; refused when they cannot be sent again
      (11, 'stock_return_v1(uuid,uuid,uuid,text,jsonb,timestamp with time zone)', $a$  perform pg_advisory_xact_lock(hashtextextended('stock_return:'$a$,
          $b$  perform public.goods_again_hold(p_workspace_id, p_kind, p_lines);
  perform pg_advisory_xact_lock(hashtextextended('stock_return:'$b$),
      (12, 'stock_return_v1(uuid,uuid,uuid,text,jsonb,timestamp with time zone)', $a$movement_id, quantity, note)
  select p_workspace_id, p_return_id, (x ->> 'line')::uuid, p_kind, (x ->> 'source')::uuid, (x ->> 'movement')::uuid,
         (x ->> 'quantity')::numeric, x ->> 'note'
    from jsonb_array_elements(v_rows) x;$a$, $b$movement_id, quantity, note, goods_again)
  select p_workspace_id, p_return_id, (x ->> 'line')::uuid, p_kind, (x ->> 'source')::uuid, (x ->> 'movement')::uuid,
         (x ->> 'quantity')::numeric, x ->> 'note',
         (select (l ->> 'again')::boolean from jsonb_array_elements(p_lines) l where (l ->> 'return_line_id')::uuid = (x ->> 'line')::uuid)
    from jsonb_array_elements(v_rows) x;
  perform public.goods_again_check(p_workspace_id, p_kind, p_lines);$b$),
      -- whether whoever takes the goods back is asked, and what was answered
      (13, 'stock_reversible_v1(uuid,uuid[])', $a$      'reversals', coalesce(r.list,$a$, $b$      'may_go_again', coalesce(g.most > 0, g.may), 'again_most', trim_scale(g.most)::text,
      'again_whole', public.goods_again_whole(p_workspace_id, m.id),
      'reversals', coalesce(r.list,$b$),
      (14, 'stock_reversible_v1(uuid,uuid[])', $a$'movement_id', x.movement_id)$a$, $b$'movement_id', x.movement_id, 'again', x.goods_again)$b$),
      -- how much of what is left may go again, where the buyer told what it accepted
      (20, 'stock_reversible_v1(uuid,uuid[])', $a$ r on true
     where$a$, $b$ r on true
      left join lateral (select y.may, case when y.may then greatest(least(m.quantity - coalesce(r.total, 0), public.goods_again_room(p_workspace_id, m.id)), 0) end as most
        from (select m.quantity > coalesce(r.total, 0) and public.goods_may_go_again(p_workspace_id, m.id) as may) y) g on true
     where$b$),
      -- a credit note stands for the invoice it corrects: the orders behind that one are held, and told when goods are to be sent again,
      -- for a void credit note took none of them off, and none are sent on a void invoice
      (15, 'void_invoice(uuid)', $a$'invoice', p_invoice_id);$a$, $b$'invoice', coalesce(v_invoice.credit_of_invoice_id, p_invoice_id));$b$),
      (16, 'void_invoice(uuid)', $a$  perform public.invoice_goods_return(v_invoice.workspace_id, v_actor.id, p_invoice_id);$a$, $b$  perform public.invoice_goods_return(v_invoice.workspace_id, v_actor.id, p_invoice_id);
  if exists (select 1 from public.stock_reversals r where r.workspace_id = v_invoice.workspace_id and r.goods_again
       and r.source_movement_id in (select sm.movement_id
         from public.invoice_sale_movements(v_invoice.workspace_id, coalesce(v_invoice.credit_of_invoice_id, p_invoice_id)) sm)) then
    perform public.interworkspace_tell_source(v_invoice.workspace_id, 'invoice', coalesce(v_invoice.credit_of_invoice_id, p_invoice_id));
  end if;$b$),
      -- a complete purchase order opens again only by refused goods that are sent again
      (17, 'purchase_orders_guard()', $a$  if old.state in ('received', 'cancelled') then$a$, $b$  if old.state = 'cancelled' or old.state = 'received' and not (new.state = 'partly_received'
       and exists (select 1 from public.purchase_order_lines l where l.order_id = old.id and l.replaced_quantity > 0)) then$b$),
      (18, 'purchase_orders_guard()', $a$    or (old.state = 'partly_received' and new.state in ('received', 'cancelled'))) then$a$, $b$    or (old.state = 'partly_received' and new.state in ('received', 'cancelled'))
    or (old.state = 'received' and new.state = 'partly_received')) then$b$),
      -- an order is cancelled when all that left is back to be sent again: goods out, or back for good, still count. Where the buyer's
      -- linked order is complete or closed although the goods are back, it is final and could not follow: then this one stands too
      (19, 'cancel_customer_order_core(uuid,uuid,uuid,text)', $a$  if exists (select 1 from public.goods_deliveries d
              where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id) then
    raise exception 'goods were delivered from this order: invoice it' using errcode = 'DKQ03';
  end if;$a$, $b$  if exists (select 1 from public.goods_deliveries d
              where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id
                and (select bool_and(gl.quantity <= public.goods_delivery_line_again(gl)) from public.goods_delivery_lines gl
                      where gl.workspace_id = d.workspace_id and gl.delivery_id = d.id) is not true) then
    raise exception 'goods were delivered from this order: invoice it' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.goods_deliveries d
              where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id)
     and exists (select 1 from public.interworkspace_orders l join public.purchase_orders p on p.id = l.purchase_order_id
                  where l.sales_order_id = v_o.id and public.interworkspace_tells(l) and (p.state = 'received' or p.closed_at is not null and p.state <> 'cancelled')) then
    raise exception 'the order of the buyer is complete or closed and is not cancelled: neither is this one' using errcode = 'DKQ03', detail = 'buyer_done';
  end if;$b$)
      ) x(n, fn, old, new) order by n loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(('public.' || v_patch.fn)::regprocedure), v_patch.old, v_patch.new);
    if v_def is null then raise exception '% is not as expected', v_patch.fn using errcode = 'DKQ05'; end if;
    execute v_def;
  end loop;
end $do$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1481);
