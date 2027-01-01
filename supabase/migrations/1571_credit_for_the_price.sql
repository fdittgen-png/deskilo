-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A supplier's credit note for the price alone, and an applied credit note that is taken back.
--
--   * purchase_lines.price_only: the line of a credit note names an amount on the goods it corrects and no pieces of them, its quantity is
--     0. An app that does not send it goes on as before: a quantity, one where none is said.
--   * Such a line takes at most what is left of the goods it names on the bill, the credit notes before it counted. So does a line by the
--     piece once the price of its goods was credited.
--   * Goods put away at the price of their order never cost what the bill charged above that price. So a price credit first takes back that
--     part, and only what goes below the price of the order lowers the cost of the goods: once, shared over every piece of the item in the
--     order, those on hand and those sold. The VAT that cannot be deducted follows apart, as it does with a bill. A typed cost stays.
--   * take_back_supplier_credit_note_v1 undoes an applied credit note while nothing of it was used and its month is open: the bill owes it
--     again and waits again where the note alone had ended that, the goods cost what they did, and the books and the return leave it out.

-- the text p_def with p_old replaced by p_new; it stops unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language plpgsql as $fn$
begin
  if p_def is null or length(p_def) - length(replace(p_def, p_old, '')) <> length(p_old) then
    raise exception 'the text to replace does not stand exactly once: %', left(p_old, 120) using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end;
$fn$;

-- ── a line for the price alone ──────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (whoever reads the line of a purchase reads whether it corrects a price or gives goods back)
alter table public.purchase_lines add column price_only boolean not null default false;
comment on column public.purchase_lines.price_only is
  'Whether the line of a credit note corrects the price of the goods it names: an amount and no pieces, its quantity is 0.';
-- an item is still bought in a quantity above zero: the first rule says it for every line
alter table public.purchase_lines drop constraint purchase_lines_item_quantity;
alter table public.purchase_lines drop constraint purchase_lines_quantity_check;
alter table public.purchase_lines add constraint purchase_lines_quantity_check check (case when price_only then quantity = 0 else quantity > 0 end);

do $do$
declare
  v_def text := pg_get_functiondef('public.purchase_write_lines(uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  v_qty numeric;
begin$a$, $a$  v_qty numeric;
  v_price boolean;
begin$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$    v_qty := coalesce(nullif(e ->> 'quantity', '')::numeric, 1);
    if v_item is not null then$a$, $a$    -- a line for the price alone names the goods it corrects and an amount, and no pieces of them
    v_price := coalesce((e ->> 'price_only')::boolean, false);
    if v_price and not exists (select 1 from public.purchase_documents d where d.id = p_purchase_id and d.kind = 'credit_note') then
      perform public.refuse('DKG11', '{"field": "price_only", "reason": "not_a_credit_note"}'::jsonb, 'only a credit note corrects a price alone');
    end if;
    if v_price and v_gross = 0 then
      perform public.refuse('DKG11', '{"field": "gross", "reason": "not_positive"}'::jsonb, 'a price is corrected by an amount above zero');
    end if;
    v_qty := case when v_price then 0 else coalesce(nullif(e ->> 'quantity', '')::numeric, 1) end;
    if v_item is not null then$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$      if nullif(e ->> 'quantity', '') is null or v_qty <= 0 then$a$,
    $a$      if not v_price and (nullif(e ->> 'quantity', '') is null or v_qty <= 0) then$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$       cost_site_id, resource_kind, resource_id, service_id, is_service)$a$,
    $a$       cost_site_id, resource_kind, resource_id, service_id, is_service, price_only)$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$v_item, coalesce((e ->> 'is_service')::boolean, false));$a$,
    $a$v_item, coalesce((e ->> 'is_service')::boolean, false), v_price);$a$);
  execute v_def;
end
$do$;

-- The amount a line for the price alone takes is bounded by the goods it names, not by the whole bill: the bill may have other lines.
do $do$
declare
  v_def text := pg_get_functiondef('public.apply_supplier_credit_note_v1(uuid, uuid, integer, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  v_rule text;
begin$a$, $a$  v_rule text;
  v_left bigint;
begin$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$  -- up to what remains it settles the bill; the supplier owes the rest$a$,
    $a$  -- a price is credited at most for what is left of the goods the line names: their item, or their words where they have none
  select min(g.billed - g.noted) into v_left
    -- a line by the piece is asked too where the price of its goods was credited before: the pieces are no longer worth what was billed
    from (select distinct l.service_id, case when l.service_id is null then lower(btrim(l.description)) end as words
            from public.purchase_lines l where l.purchase_id = d.id
             and (l.price_only or exists (
               select 1 from public.purchase_documents c join public.purchase_lines y on y.purchase_id = c.id and y.price_only
                where c.workspace_id = p_workspace_id and c.original_document_id = b.id and c.kind = 'credit_note' and c.state = 'approved'
                  and y.service_id is not distinct from l.service_id
                  and (l.service_id is not null or lower(btrim(y.description)) = lower(btrim(l.description)))))) k
   cross join lateral (
     select coalesce(sum(x.gross_cents) filter (where n.id = b.id), 0) as billed,
            coalesce(sum(x.gross_cents) filter (where n.id not in (b.id, d.id)), 0) as noted,
            coalesce(sum(x.gross_cents) filter (where n.id = d.id), 0) as asked
       from public.purchase_documents n join public.purchase_lines x on x.purchase_id = n.id
      where n.workspace_id = p_workspace_id
        and (n.id in (b.id, d.id) or n.original_document_id = b.id and n.kind = 'credit_note' and n.state = 'approved')
        and x.service_id is not distinct from k.service_id
        and (k.words is null or lower(btrim(x.description)) = k.words)) g
   where g.noted + g.asked > g.billed;
  if v_left is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'lines', 'reason', 'too_much', 'left_cents', greatest(v_left, 0)),
      'the credit is larger than what is left of the line it corrects');
  end if;
  -- up to what remains it settles the bill; the supplier owes the rest$a$);
  execute v_def;
end
$do$;

-- ── what the goods cost after it ────────────────────────────────────────────────────────────────────────────
alter table public.stock_lot_vat_changes add column price_minor bigint not null default 0;
comment on column public.stock_lot_vat_changes.price_minor is
  'What credits of the price change in the cost of the lot from that day on, below zero; amount_minor is the VAT that cannot be deducted.';

-- Whether the line of an approved bill says something about the VAT of its goods: its tax and the share that can be deducted are known, and
-- the bill was not withdrawn or credited in full.
create function public.stock_bill_line_speaks(l public.purchase_lines) returns boolean
language sql stable security definer set search_path = public as $fn$
  select l.recognition_kind not in ('prepayment', 'deposit')
     and coalesce(l.tax_cents = 0 or l.recoverable_tax_cents is not null, false)
     and (select coalesce(sum(n.gross_cents), 0) from public.purchase_documents k join public.purchase_lines n on n.purchase_id = k.id
           where k.workspace_id = l.workspace_id and k.original_document_id = l.purchase_id and k.kind = 'credit_note' and k.state = 'approved')
         < (select sum(n.gross_cents) from public.purchase_lines n where n.purchase_id = l.purchase_id);
$fn$;
comment on function public.stock_bill_line_speaks(public.purchase_lines) is
  'Whether the line of a bill says something about the VAT of its goods.';

-- Whether the price of an ordered line is one before VAT, for goods whose cost follows it. A business that charges no VAT is asked for no
-- rate: the price it enters is what it pays, with the VAT, and adding the VAT again would count it twice. Such a price is taken for one
-- before VAT only where a bill has exactly that price before VAT.
create function public.stock_order_price_net(p_order_line_id uuid) returns boolean
language sql stable security definer set search_path = public as $fn$
  select o.vat_rate_percent is not null
      or public.workspace_charges_vat_on(o.workspace_id, public.book_local_day(o.workspace_id, coalesce(h.happened_at, h.created_datetime)))
      or exists (select 1 from public.purchase_documents d
                   join public.purchase_lines x on x.purchase_id = d.id and x.service_id = o.service_id
                   join public.services s on s.id = o.service_id
                  cross join lateral public.stock_unit_factor(s.id, coalesce(nullif(x.unit, ''), s.inventory_unit)) billed
                  cross join lateral public.stock_unit_factor(s.id, coalesce(nullif(o.unit, ''), s.inventory_unit)) ordered
                  where d.workspace_id = o.workspace_id and d.purchase_order_id = o.order_id and d.kind = 'bill' and d.state = 'approved'
                    and public.stock_bill_line_speaks(x) and d.currency = h.currency and x.quantity > 0
                    and round(x.net_cents * ordered.num * billed.den / (x.quantity * ordered.den * billed.num)) = o.unit_price_cents)
    from public.purchase_order_lines o join public.purchase_orders h on h.id = o.order_id
   where o.id = p_order_line_id;
$fn$;
comment on function public.stock_order_price_net(uuid) is
  'Whether the price of an ordered line is one before VAT, for goods put away at that price.';

-- How many of the goods that came in by a movement went back to where they came from, less those a correction brought here again.
create function public.stock_sent_back(p_movement_id uuid) returns numeric
language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(r.quantity - (select coalesce(sum(k.quantity), 0) from public.stock_reversals k
                                     where k.workspace_id = r.workspace_id and k.source_movement_id = r.movement_id)), 0)
    from public.stock_reversals r join public.stock_movements m on m.id = r.source_movement_id and m.workspace_id = r.workspace_id
   where m.id = p_movement_id;
$fn$;
comment on function public.stock_sent_back(uuid) is
  'How many of the goods that came in by a movement went back to where they came from.';

-- What the standing credits of the price of one item in one order take, in the order they were applied: credited_cents of it, of which
-- lowers_cents is below the price of the order; what is above that price was never in the cost of goods. base_cents is what the pieces that
-- share it come to at the price of the order: the pieces that were billed and not credited, or those that arrived and were not sent back
-- where these are more. A piece credited because it never came is none of those that arrived, so the goods never lose more than the credit. Papers in another currency than the order say nothing. The amounts have the VAT where the price of the order has it.
create function public.stock_price_credits(p_order_id uuid, p_item_id uuid)
returns table (credit_id uuid, credited_cents numeric, lowers_cents numeric, base_cents numeric)
language sql stable security definer set search_path = public as $fn$
  with ordered as (
    select sum(l.quantity * l.unit_price_cents * 100 / (100 + case when l.price_gross then l.vat_rate_percent else 0 end))
             / nullif(case when bool_and(f.num is not null) then sum(l.quantity * f.num / f.den) end, 0) as price,
           bool_and(public.stock_order_price_net(l.id)) as net, h.currency, h.workspace_id, s.id as item_id, s.inventory_unit
      from public.purchase_order_lines l
      join public.purchase_orders h on h.id = l.order_id
      join public.services s on s.id = l.service_id
      left join lateral public.stock_unit_factor(s.id, coalesce(nullif(l.unit, ''), s.inventory_unit)) f on true
     where l.order_id = p_order_id and l.service_id = p_item_id
     group by h.currency, h.workspace_id, s.id, s.inventory_unit
  ), papers as (
    select d.id, d.kind = 'bill' as bill, coalesce(d.decided_at, coalesce(d.happened_at, d.created_datetime)) as decided, x.price_only,
           case when o.net then coalesce(x.net_cents, x.gross_cents - coalesce(x.tax_cents, 0))
                else x.gross_cents - coalesce(x.recoverable_tax_cents, 0) end as amount,
           x.quantity * f.num / f.den as pieces
      from ordered o
      join public.purchase_documents b on b.workspace_id = o.workspace_id and b.purchase_order_id = p_order_id and b.kind = 'bill'
       and b.state = 'approved' and b.currency = o.currency
      join public.purchase_documents d on d.workspace_id = b.workspace_id and d.state = 'approved'
       and (d.id = b.id or d.original_document_id = b.id and d.kind = 'credit_note')
      join public.purchase_lines x on x.purchase_id = d.id and x.service_id = o.item_id and x.recognition_kind not in ('prepayment', 'deposit')
      left join lateral public.stock_unit_factor(o.item_id, coalesce(nullif(x.unit, ''), o.inventory_unit)) f on true
  ), charged as (
    -- what was billed less what was given back by the piece; unknown where a unit does not convert
    select sum(case when p.bill then p.amount when p.price_only then 0 else -p.amount end) as amount,
           case when bool_and(p.pieces is not null) then sum(case when p.bill then p.pieces else -p.pieces end) end as pieces
      from papers p
  ), notes as (
    select p.id, sum(p.amount) as amount, sum(sum(p.amount)) over (order by min(p.decided), p.id) as upto
      from papers p where p.price_only group by p.id
  ), arrived as (
    select coalesce(sum(a.inventory_quantity - public.stock_sent_back(a.movement_id)), 0) as pieces
      from public.stock_receipt_allocations a join public.purchase_order_lines l on l.id = a.order_line_id
     where l.order_id = p_order_id and a.item_id = p_item_id
  )
  select n.id, n.amount,
         least(greatest(o.price * c.pieces - c.amount + n.upto, 0), n.upto)
           - least(greatest(o.price * c.pieces - c.amount + n.upto - n.amount, 0), n.upto - n.amount),
         o.price * greatest(c.pieces, a.pieces)
    from notes n cross join ordered o cross join charged c cross join arrived a
   where o.price > 0 and c.pieces > 0;
$fn$;
comment on function public.stock_price_credits(uuid, uuid) is
  'The standing credits of the price of an item in an order: how much of each goes below the price of the order, and what the pieces that share it come to.';

-- What the credits of the price change in the cost of one lot, below zero or zero: its share of what goes below the price of the order. The
-- lots of the order and item share it in one order and one rounding, so together they carry it once.
create function public.stock_lot_price_change(p_lot_id uuid) returns bigint
language sql stable security definer set search_path = public as $fn$
  with bought as (
    select distinct z.order_id, m.item_id from public.stock_receipt_allocations m
      join public.purchase_order_lines z on z.id = m.order_line_id where m.lot_id = p_lot_id
  ), credited as (
    select sum(c.lowers_cents) / nullif(max(c.base_cents), 0) as share from bought b cross join lateral public.stock_price_credits(b.order_id, b.item_id) c
  ), goods as (
    select l.id, coalesce(l.happened_at, l.created_datetime) as happened,
           l.total_cost_minor - (select sum(c.amount_minor + c.price_minor) from public.stock_lot_vat_changes c where c.lot_id = l.id) as cost
      from public.stock_lots l
     where l.id in (select a.lot_id from bought b join public.purchase_order_lines y on y.order_id = b.order_id
                      join public.stock_receipt_allocations a on a.order_line_id = y.id and a.item_id = b.item_id)
       and exists (select 1 from public.stock_lot_vat_changes c where c.lot_id = l.id)
  ), upto as (
    select coalesce(sum(g.cost) filter (where (g.happened, g.id) < (me.happened, me.id)), 0) as before, max(me.cost) as cost
      from goods me cross join goods g where me.id = p_lot_id
  )
  select coalesce((select (round(u.before * c.share) - round((u.before + u.cost) * c.share))::bigint from upto u cross join credited c), 0);
$fn$;
comment on function public.stock_lot_price_change(uuid) is
  'What the credits of the price change in the cost of a lot that follows the price of its order: its share, below zero or zero.';

-- restates 1484
-- The VAT in the cost of a lot: what the bills of the order say cannot be deducted, less what was credited of it with the price.
create or replace function public.stock_lot_vat(p_lot_id uuid) returns bigint
language sql stable security definer set search_path = public as $fn$
  with bought as (
    select distinct z.order_id, m.item_id, z.workspace_id from public.stock_receipt_allocations m
      join public.purchase_order_lines z on z.id = m.order_line_id where m.lot_id = p_lot_id
  ), papers as (
    -- the lines of the approved bills of that order that say something about the item
    select x.purchase_id, x.service_id, x.tax_cents - coalesce(x.recoverable_tax_cents, 0) as vat, x.net_cents as net
      from bought b
      join public.purchase_documents d on d.workspace_id = b.workspace_id and d.purchase_order_id = b.order_id
       and d.kind = 'bill' and d.state = 'approved'
      join public.purchase_lines x on x.purchase_id = d.id and x.service_id = b.item_id
     where public.stock_bill_line_speaks(x)
  ), credited as (
    -- what was credited of their price; one that does not say what can be deducted says nothing here
    select -(x.tax_cents - coalesce(x.recoverable_tax_cents, 0)) as vat, -x.net_cents as net
      from (select distinct p.purchase_id, p.service_id from papers p) p
      join public.purchase_documents k on k.original_document_id = p.purchase_id and k.kind = 'credit_note' and k.state = 'approved'
      join public.purchase_lines x on x.purchase_id = k.id and x.service_id = p.service_id and x.price_only
     where x.tax_cents = 0 or x.recoverable_tax_cents is not null
  ), goods as (
    -- the lots of that order and item that follow the price of the order, each with its cost before VAT
    select l.id, coalesce(l.happened_at, l.created_datetime) as happened, a.order_line_id, o.vat_rate_percent, l.workspace_id,
           l.total_cost_minor - (select sum(c.amount_minor) from public.stock_lot_vat_changes c where c.lot_id = l.id) as net
      from (select distinct x.lot_id, x.order_line_id, x.item_id from bought b
              join public.purchase_order_lines y on y.order_id = b.order_id
              join public.stock_receipt_allocations x on x.order_line_id = y.id and x.item_id = b.item_id) a
      join public.purchase_order_lines o on o.id = a.order_line_id
      join public.stock_lots l on l.id = a.lot_id
     where exists (select 1 from public.stock_lot_vat_changes c where c.lot_id = l.id)
       and public.stock_order_price_net(o.id)
  ), me as (
    select g.* from goods g where g.id = p_lot_id
  ), billed as (
    select sum(p.vat) as vat, sum(p.net) as net from (select vat, net from papers union all select vat, net from credited) p
  ), told as (
    select b.vat, b.net, true as by_bill from billed b where b.net > 0
    union all
    select me.vat_rate_percent, 100, false from me join public.workspaces w on w.id = me.workspace_id
     where me.vat_rate_percent > 0 and not exists (select 1 from billed b where b.net > 0)
       -- a business that never said how it stands to VAT is not taken for one that deducts none
       and w.vat_regime_confirmed_at is not null
       and not public.workspace_charges_vat_on(me.workspace_id, public.book_local_day(me.workspace_id, me.happened))
  ), upto as (
    select coalesce(sum(g.net) filter (where (g.happened, g.id) < (me.happened, me.id)), 0) as before, max(me.net) as net
      from me cross join told t join goods g on t.by_bill or g.order_line_id = me.order_line_id
  )
  select coalesce((select (round((u.before + u.net) * t.vat / t.net) - round(u.before * t.vat / t.net))::bigint from upto u cross join told t), 0);
$fn$;

-- restates 1484
-- The price first and the VAT after it: the VAT of a lot is worked out on what its goods cost before VAT.
create or replace function public.stock_order_vat_follow(p_order_id uuid, p_day date) returns void
language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_day date := p_day;
  v_next date;
  v_lot uuid;
  v_vat boolean;
  v_change bigint;
begin
  select o.workspace_id into v_ws from public.purchase_orders o where o.id = p_order_id for update;
  if v_ws is null then return; end if;
  -- a closed month keeps its value: what changes counts from the first day after it
  loop
    select max(p.period_to) + 1 into v_next from public.book_periods p
     where p.workspace_id = v_ws and p.reopened_at is null and v_day between p.period_from and p.period_to;
    exit when v_next is null;
    v_day := v_next;
  end loop;
  for v_vat, v_lot in
    select part.vat, l.id from public.stock_lots l cross join (values (false), (true)) part (vat)
     where l.id in (select a.lot_id from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id
                     where o.order_id = p_order_id)
       and exists (select 1 from public.stock_lot_vat_changes c where c.lot_id = l.id)
     order by part.vat, l.created_datetime, l.id
  loop
    v_change := case when v_vat then public.stock_lot_vat(v_lot) else public.stock_lot_price_change(v_lot) end
              - (select sum(case when v_vat then c.amount_minor else c.price_minor end) from public.stock_lot_vat_changes c where c.lot_id = v_lot);
    continue when v_change = 0;
    -- never before the goods were there, and never before the change it replaces
    insert into public.stock_lot_vat_changes (workspace_id, lot_id, counts_from, amount_minor, price_minor)
    select v_ws, v_lot, greatest(v_day, max(c.counts_from)), case when v_vat then v_change else 0 end, case when v_vat then 0 else v_change end
      from public.stock_lot_vat_changes c where c.lot_id = v_lot
    on conflict (lot_id, counts_from) do update set amount_minor = public.stock_lot_vat_changes.amount_minor + excluded.amount_minor,
                                                    price_minor = public.stock_lot_vat_changes.price_minor + excluded.price_minor;
    update public.stock_lots set total_cost_minor = total_cost_minor + v_change where id = v_lot;
  end loop;
end;
$fn$;
comment on function public.stock_order_vat_follow(uuid, date) is
  'Brings the cost of the goods put away of an order to the VAT and the credited price that are known now, from a day on: called when goods are put away and when a bill, a credit note or its VAT changes.';

-- restates 1484
-- a reader of an earlier moment leaves out what counts only after it, the VAT and the credited price alike
create or replace function public.stock_lot_vat_after(p_lot_id uuid, p_at timestamptz) returns bigint
language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(c.amount_minor + c.price_minor), 0)::bigint
    from public.stock_lot_vat_changes c join public.workspaces w on w.id = c.workspace_id
   where c.lot_id = p_lot_id and c.counts_from::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') >= p_at;
$fn$;
comment on function public.stock_lot_vat_after(uuid, timestamptz) is
  'The VAT and the credited price in the cost of a lot that count only from a moment on: a value at that moment is read without them.';

-- restates 1484
-- the VAT of a credit note that is said later moves the goods of the order of its bill
create or replace function public.purchase_lines_goods_vat() returns trigger
language plpgsql security definer set search_path = public as $fn$
begin
  perform public.stock_order_vat_follow(coalesce(d.purchase_order_id, b.purchase_order_id), public.purchase_day(d, coalesce(nullif(w.timezone, ''), 'UTC')))
    from public.purchase_documents d join public.workspaces w on w.id = d.workspace_id
    left join public.purchase_documents b on b.id = d.original_document_id and b.workspace_id = d.workspace_id
   where d.id = new.purchase_id and d.kind in ('bill', 'credit_note') and d.state = 'approved'
     and coalesce(d.purchase_order_id, b.purchase_order_id) is not null;
  return null;
end;
$fn$;
comment on function public.purchase_lines_goods_vat() is
  'After the VAT of an approved bill or credit note, or the share of it that can be deducted, was said: the goods put away of its order follow.';

-- the page of the goods says how much the supplier took off their price
do $do$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.stock_trace_one(uuid, uuid)'::regprocedure),
    $a$               'source_currency', l.source_currency,$a$,
    $a$               -- and how much the supplier took off the price afterwards
               'price_credit_minor', (select -coalesce(sum(c.price_minor), 0) from public.stock_lot_vat_changes c where c.lot_id = l.id),
               'source_currency', l.source_currency,$a$);
end
$do$;

-- ── what an item costs in the report ────────────────────────────────────────────────────────────────────────
-- The part of the price credits of a bill up to a day that falls on one of its item lines, in the amount the report counts as its cost: the
-- lines of one item share what was credited of its price by what they cost, in one rounding.
create function public.purchase_line_price_credit(p_line_id uuid, p_until date, p_tz text) returns bigint
language sql stable security definer set search_path = public as $fn$
  with amounts as (
    select x.id, x.line_no, x.purchase_id, me.id as me, me.line_no as my_no,
           case when x.net_cents is null then x.gross_cents else x.net_cents + coalesce(x.nonrecoverable_tax_cents, x.tax_cents) end as cost
      from public.purchase_lines me
      join public.purchase_documents d on d.id = me.purchase_id
      join public.purchase_documents k on k.workspace_id = d.workspace_id
       and (k.id = d.id or k.original_document_id = d.id and k.kind = 'credit_note' and k.state = 'approved' and public.purchase_day(k, p_tz) <= p_until)
      join public.purchase_lines x on x.purchase_id = k.id and x.service_id = me.service_id and (k.id = d.id or x.price_only)
     where me.id = p_line_id
  ), sums as (
    select sum(a.cost) filter (where l.id is null) as credited, sum(a.cost) filter (where l.id is not null) as billed,
           sum(a.cost) filter (where l.id is not null and a.line_no < a.my_no) as before, sum(a.cost) filter (where a.id = a.me) as mine
      from amounts a left join public.purchase_lines l on l.id = a.id and l.purchase_id = (select m.purchase_id from public.purchase_lines m where m.id = p_line_id)
  )
  select coalesce((select (round(s.credited * (coalesce(s.before, 0) + s.mine) / nullif(s.billed, 0))
                         - round(s.credited * coalesce(s.before, 0) / nullif(s.billed, 0)))::bigint from sums s), 0);
$fn$;
comment on function public.purchase_line_price_credit(uuid, date, text) is
  'What was credited of the price of an item line of a bill up to a day: its share, in the amount the item report counts as cost.';

-- restates 0675: 3 of 299 lines change
CREATE OR REPLACE FUNCTION public.kpi_item_margins(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- A technical bound on the listed rows, not a business value.
  c_rows constant int := 20;
  v_currency text; v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_method text; v_mixed boolean;
  v_lines jsonb; v_sales jsonb; v_cost jsonb;
  -- What one unit of the stock of an item costs, for what a composed item is made of.
  v_part_cost jsonb;
  v_prices jsonb; v_products jsonb; v_vendors jsonb;
  v_unresolved int; v_ambiguous int; v_cost_unresolved int;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'items.unit_prices')
     or not public.kpi_readable(p_workspace_id, 'items.product_margin') then
    raise exception 'not allowed to read the item figures of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    raise exception 'the purchase figures are not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + interval '23 months' then
    raise exception 'the KPI months must be YYYY-MM, from <= to, at most 24 months'
      using errcode = '22023';
  end if;

  select w.currency_code, coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  if v_currency is null or btrim(v_currency) = '' then
    raise exception 'the workspace has no currency' using errcode = '22023';
  end if;
  v_currency := upper(v_currency);
  v_now_month := to_char(public.business_now(p_workspace_id) at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date - 1;
  v_method := coalesce(public.setting_value(p_workspace_id, 'purchase.item_cost_method') #>> '{}', 'average');
  if v_method not in ('average', 'last') then v_method := 'average'; end if;

  -- Every item line of an approved bill or receipt dated up to the end of
  -- the period: its item (the line's own, else the supply its receipt
  -- restocked), units, cost and supplier.
  with raw as (
    select l.id, coalesce(l.happened_at, l.created_datetime) as happened, d.supplier_id, upper(d.currency) as currency,
           coalesce(d.original_date, d.received_on) as dated,
           coalesce(l.service_id,
             (select s.id from public.services s
               where s.workspace_id = p_workspace_id
                 and s.id::text = l.supply ->> 'service_id')) as item,
           -- How many items carry the name of a supply that names no item:
           -- never a match, only counted.
           (select count(*) from public.services s
             where s.workspace_id = p_workspace_id
               and lower(btrim(s.name)) = lower(btrim(l.supply ->> 'name'))) as namesakes,
           case when l.service_id is null and (l.supply ->> 'quantity') ~ '^[0-9]+(\.[0-9]+)?$'
                then (l.supply ->> 'quantity')::numeric else l.quantity end as qty,
           -- A supply is counted in the unit of the stock; a line says the unit it was bought in.
           case when l.service_id is not null then nullif(btrim(l.unit), '') end as bought_in,
           case when l.net_cents is null then l.gross_cents
                when l.nonrecoverable_tax_cents is null then l.net_cents + l.tax_cents
                else l.net_cents + l.nonrecoverable_tax_cents end::bigint
             -- a price that was credited is not what the item cost
             - case when d.kind = 'bill' and l.service_id is not null then public.purchase_line_price_credit(l.id, v_cut, v_tz) else 0 end as cost
      from public.purchase_lines l
      join public.purchase_documents d on d.id = l.purchase_id and d.workspace_id = l.workspace_id
     where l.workspace_id = p_workspace_id and d.state = 'approved'
       and d.kind in ('bill', 'member_receipt')
       and coalesce(d.original_date, d.received_on) <= v_cut
       and (l.service_id is not null or l.supply is not null)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'item', r.item, 'supplier_id', r.supplier_id, 'currency', r.currency,
           'dated', r.dated, 'created', r.happened, 'qty', r.qty, 'cost', r.cost,
           -- the same quantity in the unit of the stock; null when the unit does not convert to it
           'stocked', (select r.qty * f.num / f.den
                         from public.services s
                        cross join lateral public.unit_factor(p_workspace_id, s.id, r.bought_in, s.inventory_unit) f
                        where s.id = r.item),
           'in_range', r.dated >= v_start)) filter (where r.item is not null and r.qty > 0), '[]'::jsonb),
         count(*) filter (where r.item is null and r.dated >= v_start and r.namesakes <= 1),
         count(*) filter (where r.item is null and r.dated >= v_start and r.namesakes > 1),
         -- ... and every such line the unit costs read, up to the period's
         -- end: an earlier purchase of an item left out moves its cost.
         count(*) filter (where r.item is null)
    into v_lines, v_unresolved, v_ambiguous, v_cost_unresolved
    from raw r;

  -- What each item sold in the months: the confirmed consumptions, by their
  -- billing month, net of VAT. A consumption that took the components of its
  -- item says them in its movements; 'own' counts the units sold as themselves.
  with sold as (
          select e.id, (e.payload ->> 'service_id')::uuid as item,
                 coalesce((e.payload ->> 'quantity')::numeric, 1) as units,
                 public.vat_split_net(le.amount_cents, coalesce(le.vat_percent, 0)) as net
            from public.events e
            join public.ledger_entries le on le.event_id = e.id and le.kind = 'charge'
             and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
           where e.workspace_id = p_workspace_id and e.type = 'service_charge'
             and e.status = 'confirmed' and le.period between p_from and p_to
             and (e.payload ->> 'service_id') ~ '^[0-9a-f-]{36}$'
  ), taken as (
    select m.event_id, m.item_id as part, sum(m.quantity) as quantity
      from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.reason = 'sale' and m.composition_id is not null
       and m.event_id in (select s.id from sold s)
     group by 1, 2
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'item', x.item, 'units', x.units, 'net', x.net, 'own', x.own,
           'parts', (select jsonb_object_agg(p.part, p.quantity)
                       from (select t.part, sum(t.quantity) as quantity from taken t
                              where t.event_id in (select s.id from sold s where s.item = x.item)
                              group by 1) p))), '[]'::jsonb)
    into v_sales
    from (select s.item, sum(s.units) as units, sum(s.net) as net,
                 coalesce(sum(s.units) filter (where not exists (select 1 from taken t where t.event_id = s.id)), 0) as own
            from sold s group by 1) x;

  v_mixed := exists (select 1 from jsonb_array_elements(v_lines) e
                      where e ->> 'currency' <> v_currency);

  -- What one unit of each item costs at the end of the period, by the method.
  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, supplier_id uuid, currency text, dated date, created timestamptz,
      qty numeric, cost bigint, in_range boolean)
  )
  select coalesce(jsonb_object_agg(c.item, c.unit_cost), '{}'::jsonb)
    into v_cost
    from (select l.item,
                 case when v_method = 'last'
                      then (array_agg(l.cost / l.qty order by l.dated desc, l.created desc))[1]
                      else sum(l.cost) / nullif(sum(l.qty), 0) end as unit_cost
            from lines l group by 1) c;

  -- The same per unit of the stock, in which the movements of a component count;
  -- unknown when a bill it rests on names a unit that does not convert.
  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, dated date, created timestamptz, stocked numeric, cost bigint)
  )
  select coalesce(jsonb_object_agg(c.item, c.unit_cost), '{}'::jsonb)
    into v_part_cost
    from (select l.item,
                 case when v_method = 'last'
                      then (array_agg(l.cost / nullif(l.stocked, 0) order by l.dated desc, l.created desc))[1]
                      when bool_and(l.stocked is not null) then sum(l.cost) / nullif(sum(l.stocked), 0) end as unit_cost
            from lines l group by 1) c;

  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, supplier_id uuid, currency text, dated date, created timestamptz,
      qty numeric, cost bigint, in_range boolean)
  ), pairs as (
    select l.item, l.supplier_id, sum(l.qty) as units, sum(l.cost) as cost,
           row_number() over (order by sum(l.cost) desc, l.item, l.supplier_id) as rank
      from lines l where l.in_range group by 1, 2
  )
  select jsonb_build_object(
           'items', (select count(distinct item) from pairs),
           'lines', (select count(*) from lines where in_range),
           'unresolved_lines', v_unresolved,
           'ambiguous_lines', v_ambiguous,
           'cost_minor', case when v_mixed then null else (select coalesce(sum(cost), 0) from pairs)::text end,
           'rows', coalesce((select jsonb_agg(jsonb_build_object(
                     'item_id', p.item, 'item', s.name, 'supplier_id', p.supplier_id,
                     'supplier', sp.name, 'units', p.units,
                     'cost_minor', case when v_mixed then null else p.cost::text end,
                     'unit_price_minor', case when v_mixed then null else round(p.cost / p.units)::text end)
                   order by p.rank)
                   from pairs p
                   join public.services s on s.id = p.item
                   left join public.suppliers sp on sp.id = p.supplier_id
                  where p.rank <= c_rows), '[]'::jsonb))
    into v_prices;

  with sales as (
    select * from jsonb_to_recordset(v_sales) x(item uuid, units numeric, net bigint, own numeric, parts jsonb)
  ), costed as (
    -- A composed item costs what its components cost, all of them or none; what was sold as itself, its own cost.
    select s.item, s.units, s.net,
           case when s.parts is null then (v_cost ->> s.item::text)::numeric
                else (made.cost + case when s.own = 0 then 0 else s.own * (v_cost ->> s.item::text)::numeric end)
                     / nullif(s.units, 0) end as unit_cost
      from sales s
     cross join lateral (
       select case when bool_and(v_part_cost ->> p.key is not null)
                   then sum(p.value::numeric * (v_part_cost ->> p.key)::numeric) end as cost
         from jsonb_each_text(coalesce(s.parts, '{}'::jsonb)) p) made
  ), rows as (
    select c.*, case when c.unit_cost is null then null else round(c.units * c.unit_cost)::bigint end as cogs,
           row_number() over (order by c.net desc, c.item) as rank
      from costed c
  )
  select jsonb_build_object(
           'method', v_method,
           'items', count(*),
           'uncosted', count(*) filter (where unit_cost is null),
           'unresolved_cost_lines', v_cost_unresolved,
           'revenue_minor', case when v_mixed then null else coalesce(sum(net), 0)::text end,
           -- The cost and margin of the costed items only, with their
           -- revenue beside them; none costed: unknown, never 0.
           'costed_revenue_minor', case when v_mixed or (count(*) > 0 and count(cogs) = 0) then null
                                        else coalesce(sum(net) filter (where cogs is not null), 0)::text end,
           'cost_minor', case when v_mixed or (count(*) > 0 and count(cogs) = 0) then null
                              else coalesce(sum(cogs) filter (where cogs is not null), 0)::text end,
           'margin_minor', case when v_mixed or (count(*) > 0 and count(cogs) = 0) then null
                                else coalesce(sum(net - cogs) filter (where cogs is not null), 0)::text end,
           'rows', coalesce(jsonb_agg(jsonb_build_object(
                     'item_id', r.item, 'item', sv.name, 'units', r.units,
                     'revenue_minor', case when v_mixed then null else r.net::text end,
                     'unit_cost_minor', case when v_mixed or r.unit_cost is null then null
                                             else round(r.unit_cost)::text end,
                     'cost_minor', case when v_mixed then null else r.cogs::text end,
                     'margin_minor', case when v_mixed or r.cogs is null then null
                                          else (r.net - r.cogs)::text end)
                   order by r.rank) filter (where r.rank <= c_rows), '[]'::jsonb))
    into v_products
    from rows r join public.services sv on sv.id = r.item;

  -- Each supplier against the lowest unit price paid for the same item in
  -- the months: what its units cost above that price.
  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, supplier_id uuid, currency text, dated date, created timestamptz,
      qty numeric, cost bigint, in_range boolean)
  ), bought as (
    select l.supplier_id, l.item, sum(l.qty) as units, sum(l.cost) as cost,
           sum(l.cost) / sum(l.qty) as unit_price
      from lines l
     where l.in_range and l.supplier_id is not null
     group by 1, 2
  ), priced as (
    select b.*, min(b.unit_price) over (partition by b.item) as lowest,
           count(*) over (partition by b.item) as offers
      from bought b
  ), per_supplier as (
    select p.supplier_id, count(*) as items,
           count(*) filter (where p.offers > 1) as compared,
           sum(p.units) as units, sum(p.cost) as cost,
           round(sum((p.unit_price - p.lowest) * p.units))::bigint as premium
      from priced p group by 1
  )
  select jsonb_build_object(
           'suppliers', count(*),
           'margin_minor', null,
           'premium_minor', case when v_mixed then null else coalesce(sum(premium), 0)::text end,
           'rows', coalesce(jsonb_agg(jsonb_build_object(
                     'supplier_id', p.supplier_id, 'supplier', sp.name,
                     'items', p.items, 'compared_items', p.compared, 'units', p.units,
                     'cost_minor', case when v_mixed then null else p.cost::text end,
                     'premium_minor', case when v_mixed then null else p.premium::text end)
                   order by p.premium desc, sp.name, p.supplier_id), '[]'::jsonb))
    into v_vendors
    from per_supplier p join public.suppliers sp on sp.id = p.supplier_id;

  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  -- The supplier margin is never known (see above); the products' margin
  -- leaves the uncosted items out.
  v_reasons := v_reasons || 'no_consumption_link'::text;
  if (v_products ->> 'uncosted')::int > 0 then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'uncosted_items'::text;
  end if;
  if v_unresolved + v_ambiguous + v_cost_unresolved > 0 then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'unresolved_items'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'items.margins', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz, 'cutoff', v_cut,
    'currency', v_currency,
    'cost_method', v_method,
    'unit_prices', v_prices,
    'products', v_products,
    'vendors', v_vendors,
    'quality', to_jsonb(array(select distinct q from unnest(v_quality) q order by q)),
    'reasons', to_jsonb(v_reasons),
    'computed_at', public.business_now(p_workspace_id));
end
$function$;

-- ── what the pages are told ─────────────────────────────────────────────────────────────────────────────────
-- What an applied credit of the price did to the goods of its bill: how much of it lowers the value of what is on hand today, how much the
-- cost of what was sold or used (goods sent back to the supplier are neither), both in the currency of the business, and how much took back what was above the price of the order, in the currency
-- of the bill. Null for a note without such a line.
create function public.purchase_credit_goods_json(p_credit_id uuid) returns jsonb
language sql stable security definer set search_path = public as $fn$
  with note as (
    select d.id, b.purchase_order_id as order_id from public.purchase_documents d
      join public.purchase_documents b on b.id = d.original_document_id and b.workspace_id = d.workspace_id
     where d.id = p_credit_id and d.kind = 'credit_note' and d.state = 'approved'
  ), items as (
    select distinct n.order_id, x.service_id as item_id from note n join public.purchase_lines x on x.purchase_id = n.id
     where x.price_only and x.service_id is not null
  ), mine as (
    -- the share of this note in all that lowers the goods of the item
    select i.order_id, i.item_id, sum(c.credited_cents - c.lowers_cents) filter (where c.credit_id = p_credit_id) as above,
           coalesce(sum(c.lowers_cents) filter (where c.credit_id = p_credit_id) / nullif(sum(c.lowers_cents), 0), 0) as share
      from items i left join lateral public.stock_price_credits(i.order_id, i.item_id) c on true
     group by i.order_id, i.item_id
  ), lots as (
    select m.share * -(select sum(c.price_minor) from public.stock_lot_vat_changes c where c.lot_id = l.id) as lowered,
           (select coalesce(sum(q.quantity), 0) from public.stock_balances q
             where q.lot_id = l.id and not public.stock_place_is_virtual(q.location_id)) / l.quantity_received as here,
           (select coalesce(sum(public.stock_sent_back(a.movement_id)), 0) from public.stock_receipt_allocations a
             where a.lot_id = l.id) / l.quantity_received as sent_back
      from mine m join public.stock_lots l
        on l.id in (select a.lot_id from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id
                     where o.order_id = m.order_id and a.item_id = m.item_id)
       and exists (select 1 from public.stock_lot_vat_changes c where c.lot_id = l.id)
  )
  select jsonb_build_object('on_hand_minor', t.here, 'gone_minor', t.lowered - t.here, 'above_order_cents', (select round(coalesce(sum(m.above), 0)) from mine m))
    from (select round(coalesce(sum(l.lowered * l.here), 0)) as here,
                 round(coalesce(sum(l.lowered * greatest(l.here, 1 - l.sent_back)), 0)) as lowered from lots l) t
   where exists (select 1 from items);
$fn$;
comment on function public.purchase_credit_goods_json(uuid) is
  'What an applied credit of the price did to the goods of its bill: on hand, gone out, and above the price of the order.';

do $do$
declare
  v_def text := pg_get_functiondef('public.purchase_detail_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$                                                               'unit', l.unit, 'gross_cents', l.gross_cents) order by l.line_no)$a$,
    $a$                                                               'unit', l.unit, 'gross_cents', l.gross_cents, 'net_cents', l.net_cents,
                                                               'price_only', l.price_only) order by l.line_no)$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$public.purchase_place_name(l), 'is_service', l.is_service)$a$,
    $a$public.purchase_place_name(l), 'is_service', l.is_service, 'price_only', l.price_only)$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$    'credit_applied', d.kind = 'credit_note' and exists ($a$,
    $a$    'credit_goods', case when v_wide and d.kind = 'credit_note' and public.stock_sees_cost(p_workspace_id) then public.purchase_credit_goods_json(d.id) end,
    -- a note that was taken back is applied no more
    'credit_applied', d.kind = 'credit_note' and d.state = 'approved' and exists ($a$);
  execute v_def;
end
$do$;

-- ── an applied note is taken back ───────────────────────────────────────────────────────────────────────────
-- the decision fields of a note that was taken back name who took it back
alter table public.purchase_documents drop constraint purchase_documents_approval_check;
alter table public.purchase_documents add constraint purchase_documents_approval_check
  check ((state = 'approved') = (approved_event_id is not null or decided_by_member_id is not null and state not in ('rejected', 'cancelled')));
-- what a note settled is taken back by a row of its own, as a payment is
alter table public.purchase_settlement_allocations drop constraint purchase_settlement_allocations_source_check;
alter table public.purchase_settlement_allocations add constraint purchase_settlement_allocations_source_check
  check ((kind = 'offset') = (invoice_id is not null)
     and (kind <> 'credit' or credit_document_id is not null)
     and (credit_document_id is null or kind in ('credit', 'reversal'))
     and (payment_id is null) = (kind = 'offset' or credit_document_id is not null)
     and (supplier_credit_id is null or credit_document_id is not null));

do $do$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.purchase_documents_guard()'::regprocedure),
    $a$                and o - 'original_date' = n - 'original_date') then$a$,
    $a$                and o - 'original_date' = n - 'original_date')
       -- an applied credit note is taken back by its command alone, which says who and why
       and not (old.state = 'approved' and new.state = 'cancelled' and old.kind = 'credit_note'
                and coalesce(current_setting('deskilo.purchase_take_back', true), '') = old.id::text
                and o - array['state', 'decided_by_member_id', 'decided_at', 'decision_reason']
                  = n - array['state', 'decided_by_member_id', 'decided_at', 'decision_reason']) then$a$);
  -- a note that was taken back leaves the supplier owing nothing
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.purchase_supplier_credit_left(uuid)'::regprocedure),
    $a$  select c.amount_cents
       -$a$, $a$  select case when d.state = 'approved' then c.amount_cents else 0 end
       -$a$),
    $a$    from public.purchase_supplier_credits c where c.id = p_credit_id;$a$,
    $a$    from public.purchase_supplier_credits c join public.purchase_documents d on d.id = c.credit_document_id where c.id = p_credit_id;$a$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.supplier_credits_v1(uuid)'::regprocedure),
    $a$   where c.workspace_id = p_workspace_id;$a$,
    $a$   where c.workspace_id = p_workspace_id
     and exists (select 1 from public.purchase_documents d where d.id = c.credit_document_id and d.state = 'approved');$a$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.purchase_settlements(uuid, uuid)'::regprocedure),
    $a$c on c.workspace_id = p_workspace_id) x$a$,
    $a$c on c.workspace_id = p_workspace_id
              join public.purchase_documents n on n.id = c.credit_document_id and n.state = 'approved') x$a$);
end
$do$;

create or replace function public.take_back_supplier_credit_note_v1(p_workspace_id uuid, p_credit_id uuid, p_revision integer, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  b public.purchase_documents;
  o public.purchase_obligations;
  c public.purchase_supplier_credits;
  a public.purchase_settlement_allocations;
  v_amount bigint;
  v_day date;
  v_rule text;
  v_result jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'approveExpenses', 'purchases',
    'taking back a credit note is not available', 'purchases are switched off in this space');
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request", "reason": "missing"}'::jsonb, 'taking back a credit note has its request id');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKG11', '{"field": "reason", "reason": "missing"}'::jsonb, 'state why the credit note is taken back');
  end if;
  v_digest := md5(v_me::text || p_credit_id::text || coalesce(p_revision, 0)::text || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'take_back_credit', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into d from public.purchase_documents where id = p_credit_id and workspace_id = p_workspace_id for update;
  if d.id is null then perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase'); end if;
  if d.kind <> 'credit_note' then
    perform public.refuse('DKG11', '{"field": "kind", "reason": "not_a_credit_note"}'::jsonb, 'only a credit note is taken back');
  end if;
  -- the withdrawal of a bill that an invoice replaced stands with that invoice
  if d.state <> 'approved' or d.gives_way_to is not null then
    perform public.refuse('DKD01', jsonb_build_object('state', d.state), 'this credit note is not applied');
  end if;
  if d.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', d.revision)::text;
  end if;
  select coalesce(sum(l.gross_cents), 0)::bigint into v_amount from public.purchase_lines l where l.purchase_id = d.id;
  if d.submitter_member_id = v_me then
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, public.purchase_amount_functional(d.id, v_amount, v_me));
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must take back a credit note you captured');
    end if;
  end if;
  select public.purchase_day(d, coalesce(nullif(w.timezone, ''), 'UTC')) into v_day from public.workspaces w where w.id = p_workspace_id;
  if public.book_period_closed(p_workspace_id, v_day) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_day, 'what', 'credit_note'), 'the day of the credit note lies in a closed period');
  end if;
  select * into b from public.purchase_documents where id = d.original_document_id and workspace_id = p_workspace_id;
  select * into o from public.purchase_obligations
   where purchase_id = b.id and workspace_id = p_workspace_id and creditor_kind = 'supplier' for update;
  select * into c from public.purchase_supplier_credits where credit_document_id = d.id and workspace_id = p_workspace_id for update;
  if c.id is not null and public.purchase_supplier_credit_left(c.id) <> c.amount_cents then
    perform public.refuse('DKG11', jsonb_build_object('field', 'credit', 'reason', 'used'), 'a part of what the supplier owes from it was used or paid back');
  end if;

  perform set_config('deskilo.purchase_take_back', d.id::text, true);
  update public.purchase_documents
     set state = 'cancelled', decided_by_member_id = v_me, decided_at = public.business_now(p_workspace_id), decision_reason = left(btrim(p_reason), 300)
   where id = d.id;
  perform set_config('deskilo.purchase_take_back', '', true);
  select * into a from public.purchase_settlement_allocations x
   where x.workspace_id = p_workspace_id and x.credit_document_id = d.id and x.kind = 'credit' and x.supplier_credit_id is null;
  if a.id is not null then
    insert into public.purchase_settlement_allocations
      (workspace_id, obligation_id, kind, amount_cents, original_allocation_id, credit_document_id, reason, request_id, actor_member_id)
    values (a.workspace_id, a.obligation_id, 'reversal', -a.amount_cents, a.id, d.id, left(btrim(p_reason), 300), p_request_id, v_me);
  end if;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  -- a bill waits again where the comparison had ended its hold; one that a person released stays released
  if o.state = 'open' and o.hold_reason = 'variance' and o.released_at is null then
    perform public.purchase_variance_hold(o.id);
  end if;
  if b.purchase_order_id is not null then
    perform public.stock_order_vat_follow(b.purchase_order_id, public.workspace_today(p_workspace_id));
  end if;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'credit_taken_back', v_amount, d.currency, d.id);
  end if;

  select jsonb_build_object('purchase_id', d.id, 'state', 'cancelled', 'obligation', public.purchase_obligation_json(po)) into v_result
    from public.purchase_obligations po where po.id = o.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'take_back_credit', v_digest, v_result);
end;
$fn$;
comment on function public.take_back_supplier_credit_note_v1(uuid, uuid, integer, text, uuid) is
  'Undoes an applied supplier credit note, with a reason: the bill owes it again, the goods cost what they did, and the books and the VAT leave it out.';

revoke execute on function public.stock_lot_vat(uuid) from public, anon, authenticated;
revoke execute on function public.stock_order_vat_follow(uuid, date) from public, anon, authenticated;
revoke execute on function public.stock_lot_vat_after(uuid, timestamptz) from public, anon, authenticated;
revoke execute on function public.purchase_lines_goods_vat() from public, anon, authenticated;
revoke execute on function public.kpi_item_margins(uuid, text, text) from public, anon;
revoke execute on function public.stock_order_price_net(uuid) from public, anon, authenticated;
revoke execute on function public.stock_bill_line_speaks(public.purchase_lines) from public, anon, authenticated;
revoke execute on function public.stock_sent_back(uuid) from public, anon, authenticated;
revoke execute on function public.stock_price_credits(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.stock_lot_price_change(uuid) from public, anon, authenticated;
revoke execute on function public.purchase_line_price_credit(uuid, date, text) from public, anon, authenticated;
revoke execute on function public.purchase_credit_goods_json(uuid) from public, anon, authenticated;
revoke execute on function public.take_back_supplier_credit_note_v1(uuid, uuid, integer, text, uuid) from public, anon;
grant execute on function public.take_back_supplier_credit_note_v1(uuid, uuid, integer, text, uuid) to authenticated;

select public.set_deskilo_schema_version(1571);
