-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (stock_goods_trace_v1 and stock_trace_chain_v1 answer one key more of a lot's cost, which an app of the last release does not read)
--
-- Goods put away at the price of their order cost that price and the VAT the business cannot deduct.
--
-- What stood before this file, and what follows from it:
--
--   a) Who reads stock_lots.total_cost_minor. A day in the past: stock_value_at_v1 and stock_valuation_v1. The present:
--      stock_registry_page_v1, stock_cycle_scope_lines, site_figures_v1 (what the sites hold today), stock_trace_one, stock_record (the
--      cost written on a movement when it is booked, which is never changed), and sales_contribution_left and sales_contribution_v1 (the
--      cost of a sale is that of its lot, whenever it is asked). So the total stays the whole cost, the VAT in it, and only the two
--      readers of a past day take out what counts from later.
--   b) How an approved bill changes. A bill names its order while it is a draft and never after. It is approved by decide_purchase_v1
--      alone. An approval is not taken back: a credit note is written against the bill, by purchase_bill_withdraw or by
--      apply_supplier_credit_note_v1. Its VAT and the deductible share of it are said later by qualify_purchase_tax_v1. The first three
--      set a document to approved and the fourth changes its lines: a trigger on each of the two tables hears them all.
--   c) Which line of a bill belongs to which line of an order. No line number is kept: the item tells it. Two lines of an item count
--      together, on the bill and on the order. Only the part VAT has of the amount before VAT is read, so neither the unit nor the
--      currency matters. A line without an item, one for a prepayment or a deposit, and one whose VAT or share was not said tell nothing.
--      The price of an order line without a rate is before VAT in a business that charges VAT, and what is paid, tax included, in one that
--      does not: there the VAT is added only where a bill shows the same price before VAT.
--   d) Closing a month keeps no value of the stock. So the VAT never counts from a closed day: from the day after the closed months.

-- ── the VAT in the cost of a lot ────────────────────────────────────────────────────────────────────────────

create table public.stock_lot_vat_changes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  lot_id uuid not null,
  counts_from date not null,
  -- in the minor units of the business's currency; below zero where VAT is taken out again
  amount_minor bigint not null,
  unique (lot_id, counts_from),
  foreign key (workspace_id, lot_id) references public.stock_lots (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('stock_lot_vat_changes');
select public.ensure_table_guards('public.stock_lot_vat_changes', array['viewFinances', 'managePurchases'], null);
-- read through the functions of the stock, as the lots are
revoke all on public.stock_lot_vat_changes from public, anon, authenticated;
create index stock_lot_vat_changes_workspace on public.stock_lot_vat_changes (workspace_id);
comment on table public.stock_lot_vat_changes is
  'The VAT in stock_lots.total_cost_minor that the business cannot deduct: what was added or taken out, and from which day it counts. '
  'The sum of a lot is the VAT in its cost now. A lot put away at the price of its order has a row, of 0 while no VAT is known; a lot '
  'without a row (a cost somebody typed, goods from before this table) is never changed.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('stock_lot_vat_changes', null);
-- END EXPORT TABLE ROWS

-- The VAT that belongs to the cost of a lot, by what is known now. A bill of its order says which part of the amount before VAT is VAT
-- that cannot be deducted, and the lot takes that part of its own cost. While no bill says it, a business that deducts no VAT at all
-- takes the rate of the order line. The lots of an item share the amount one after the other, so that their parts add up to it.
create or replace function public.stock_lot_vat(p_lot_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  with bought as (
    select distinct z.order_id, m.item_id, z.workspace_id from public.stock_receipt_allocations m
      join public.purchase_order_lines z on z.id = m.order_line_id where m.lot_id = p_lot_id
  ), papers as (
    -- the lines of the approved bills of that order that say something about the item
    select x.tax_cents - coalesce(x.recoverable_tax_cents, 0) as vat, x.net_cents as net, x.quantity, x.unit, d.currency
      from bought b
      join public.purchase_documents d on d.workspace_id = b.workspace_id and d.purchase_order_id = b.order_id
       and d.kind = 'bill' and d.state = 'approved'
      join public.purchase_lines x on x.purchase_id = d.id and x.service_id = b.item_id
     where x.recognition_kind not in ('prepayment', 'deposit')
       and (x.tax_cents = 0 or x.recoverable_tax_cents is not null)
       -- a bill that was withdrawn or credited in full says nothing any more
       and (select coalesce(sum(n.gross_cents), 0) from public.purchase_documents k join public.purchase_lines n on n.purchase_id = k.id
             where k.workspace_id = d.workspace_id and k.original_document_id = d.id and k.kind = 'credit_note' and k.state = 'approved')
           < (select sum(n.gross_cents) from public.purchase_lines n where n.purchase_id = d.id)
  ), goods as (
    -- the lots of that order and item that follow the price of the order, each with its cost before VAT
    select l.id, l.created_datetime, a.order_line_id, o.vat_rate_percent, l.workspace_id,
           l.total_cost_minor - (select sum(c.amount_minor) from public.stock_lot_vat_changes c where c.lot_id = l.id) as net
      from (select distinct x.lot_id, x.order_line_id, x.item_id from bought b
              join public.purchase_order_lines y on y.order_id = b.order_id
              join public.stock_receipt_allocations x on x.order_line_id = y.id and x.item_id = b.item_id) a
      join public.purchase_order_lines o on o.id = a.order_line_id
      join public.purchase_orders h on h.id = o.order_id
      join public.stock_lots l on l.id = a.lot_id
     where exists (select 1 from public.stock_lot_vat_changes c where c.lot_id = l.id)
       -- A business that charges no VAT is asked for no rate: the price it enters is what it pays, with the VAT, and adding the VAT again
       -- would count it twice. Such a price is taken for one before VAT only where a bill has exactly that price before VAT.
       and (o.vat_rate_percent is not null
            or public.workspace_charges_vat_on(o.workspace_id, public.book_local_day(o.workspace_id, h.created_datetime))
            or exists (select 1 from papers p join public.services s on s.id = a.item_id
                         cross join lateral public.stock_unit_factor(s.id, coalesce(nullif(p.unit, ''), s.inventory_unit)) billed
                         cross join lateral public.stock_unit_factor(s.id, coalesce(nullif(o.unit, ''), s.inventory_unit)) ordered
                        where p.currency = h.currency and p.quantity > 0
                          and round(p.net * ordered.num * billed.den / (p.quantity * ordered.den * billed.num)) = o.unit_price_cents))
  ), me as (
    select g.* from goods g where g.id = p_lot_id
  ), billed as (
    select sum(p.vat) as vat, sum(p.net) as net from papers p
  ), told as (
    select b.vat, b.net, true as by_bill from billed b where b.net > 0
    union all
    select me.vat_rate_percent, 100, false from me join public.workspaces w on w.id = me.workspace_id
     where me.vat_rate_percent > 0 and not exists (select 1 from billed b where b.net > 0)
       -- a business that never said how it stands to VAT is not taken for one that deducts none
       and w.vat_regime_confirmed_at is not null
       and not public.workspace_charges_vat_on(me.workspace_id, public.book_local_day(me.workspace_id, me.created_datetime))
  ), upto as (
    select coalesce(sum(g.net) filter (where (g.created_datetime, g.id) < (me.created_datetime, me.id)), 0) as before, max(me.net) as net
      from me cross join told t join goods g on t.by_bill or g.order_line_id = me.order_line_id
  )
  select coalesce((select (round((u.before + u.net) * t.vat / t.net) - round(u.before * t.vat / t.net))::bigint from upto u cross join told t), 0);
$fn$;
revoke execute on function public.stock_lot_vat(uuid) from public, anon, authenticated;
comment on function public.stock_lot_vat(uuid) is
  'The VAT that belongs to the cost of a lot put away at the price of its order: by the approved bills of the order, else by the rate of the order line for a business that deducts none; 0 where nothing tells it.';

-- Brings the lots of an order to the VAT that is known now, counting from p_day. What a lot has already is replaced, never added to. Both
-- a put-away and an approval hold the order first, so that the second of two at once sees what the first one wrote.
create or replace function public.stock_order_vat_follow(p_order_id uuid, p_day date)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_day date := p_day;
  v_next date;
  v_lot uuid;
  v_change bigint;
begin
  select o.workspace_id into v_ws from public.purchase_orders o where o.id = p_order_id for update;
  if v_ws is null then return; end if;
  -- a closed month keeps its value: the VAT counts from the first day after it
  loop
    select max(p.period_to) + 1 into v_next from public.book_periods p
     where p.workspace_id = v_ws and p.reopened_at is null and v_day between p.period_from and p.period_to;
    exit when v_next is null;
    v_day := v_next;
  end loop;
  for v_lot in
    select l.id from public.stock_lots l
     where l.id in (select a.lot_id from public.stock_receipt_allocations a join public.purchase_order_lines o on o.id = a.order_line_id
                     where o.order_id = p_order_id)
       and exists (select 1 from public.stock_lot_vat_changes c where c.lot_id = l.id)
     order by l.created_datetime, l.id
  loop
    v_change := public.stock_lot_vat(v_lot) - (select sum(c.amount_minor) from public.stock_lot_vat_changes c where c.lot_id = v_lot);
    continue when v_change = 0;
    -- never before the goods were there, and never before the change it replaces
    insert into public.stock_lot_vat_changes (workspace_id, lot_id, counts_from, amount_minor)
    select v_ws, v_lot, greatest(v_day, max(c.counts_from)), v_change from public.stock_lot_vat_changes c where c.lot_id = v_lot
    on conflict (lot_id, counts_from) do update set amount_minor = public.stock_lot_vat_changes.amount_minor + excluded.amount_minor;
    update public.stock_lots set total_cost_minor = total_cost_minor + v_change where id = v_lot;
  end loop;
end;
$fn$;
revoke execute on function public.stock_order_vat_follow(uuid, date) from public, anon, authenticated;
comment on function public.stock_order_vat_follow(uuid, date) is
  'Brings the cost of the goods put away of an order to the VAT that is known now, from a day on: called when goods are put away and when a bill or its VAT changes.';

-- The part of a lot's cost that is VAT counting only from p_at on: a reader of that moment leaves it out. A day counts from its start.
create or replace function public.stock_lot_vat_after(p_lot_id uuid, p_at timestamptz)
returns bigint language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(c.amount_minor), 0)::bigint
    from public.stock_lot_vat_changes c join public.workspaces w on w.id = c.workspace_id
   where c.lot_id = p_lot_id and c.counts_from::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') >= p_at;
$fn$;
revoke execute on function public.stock_lot_vat_after(uuid, timestamptz) from public, anon, authenticated;
comment on function public.stock_lot_vat_after(uuid, timestamptz) is
  'The VAT in the cost of a lot that counts only from a moment on: a value at that moment is read without it.';

-- ── what changes the VAT of goods that lie in the stock ─────────────────────────────────────────────────────

-- A bill that is approved, or a credit note against one: the goods of its order follow, from the day of the document.
create or replace function public.purchase_documents_goods_vat()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  perform public.stock_order_vat_follow(coalesce(new.purchase_order_id, b.purchase_order_id),
            public.purchase_day(new, coalesce(nullif(w.timezone, ''), 'UTC')))
    from public.workspaces w left join public.purchase_documents b on b.id = new.original_document_id and b.workspace_id = w.id
   where w.id = new.workspace_id and coalesce(new.purchase_order_id, b.purchase_order_id) is not null;
  return null;
end;
$fn$;
revoke execute on function public.purchase_documents_goods_vat() from public, anon, authenticated;
comment on function public.purchase_documents_goods_vat() is
  'After a bill or a credit note is approved: the goods put away of its order take the VAT that cannot be deducted into their cost, or give it back.';
create trigger purchase_documents_goods_vat after insert or update of state on public.purchase_documents
  for each row when (new.state = 'approved' and new.kind in ('bill', 'credit_note')) execute function public.purchase_documents_goods_vat();

-- The VAT of an approved bill is said or changed: the goods of its order follow, from the day of the bill.
create or replace function public.purchase_lines_goods_vat()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  perform public.stock_order_vat_follow(d.purchase_order_id, public.purchase_day(d, coalesce(nullif(w.timezone, ''), 'UTC')))
    from public.purchase_documents d join public.workspaces w on w.id = d.workspace_id
   where d.id = new.purchase_id and d.kind = 'bill' and d.state = 'approved' and d.purchase_order_id is not null;
  return null;
end;
$fn$;
revoke execute on function public.purchase_lines_goods_vat() from public, anon, authenticated;
comment on function public.purchase_lines_goods_vat() is
  'After the VAT of an approved bill, or the share of it that can be deducted, was said: the goods put away of its order follow.';
create trigger purchase_lines_goods_vat after update of net_cents, tax_cents, recoverable_tax_cents on public.purchase_lines
  for each row when ((old.net_cents, old.tax_cents, old.recoverable_tax_cents) is distinct from (new.net_cents, new.tax_cents, new.recoverable_tax_cents))
  execute function public.purchase_lines_goods_vat();

-- ── putting away, and who reads the cost ────────────────────────────────────────────────────────────────────

-- replaces `p_old` where it stands exactly once, else null
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with [p_old] replaced by [p_new]; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text := pg_temp.anchor_replace(pg_get_functiondef(p_function::regprocedure), p_old, p_new);
begin
  if v is null then raise exception '%: its anchor is not there exactly once', p_function using errcode = 'DK409'; end if;
  execute v;
end
$fn$;

-- the lots at the price of the order are marked, and take the VAT that is known already
select pg_temp.patch('public.stock_put_away_apply(uuid,uuid,uuid,uuid,jsonb)', $a$'movement_id', v_mv, 'entered_quantity', p ->> 'entered', 'inventory_quantity', p ->> 'inv'));
  end loop;
$a$, $a$'movement_id', v_mv, 'entered_quantity', p ->> 'entered', 'inventory_quantity', p ->> 'inv'));
  end loop;
  insert into public.stock_lot_vat_changes (workspace_id, lot_id, counts_from, amount_minor)
  select l.workspace_id, l.id, public.workspace_today(p_workspace_id), 0 from public.stock_lots l
   where l.cost_source = 'order_price' and l.id in (select (o ->> 'lot_id')::uuid from jsonb_array_elements(v_out) o);
  if found then perform public.stock_order_vat_follow(v_order.id, public.workspace_today(p_workspace_id)); end if;
$a$);

select pg_temp.patch('public.stock_value_at_v1(uuid,timestamptz)', $a$    from q left join public.stock_lots l on l.id = q.lot_id
$a$, $a$    from q left join lateral (
      -- without the VAT that counts only from later
      select s.cost_state, s.quantity_received, s.total_cost_minor - public.stock_lot_vat_after(s.id, coalesce(p_at, now())) as total_cost_minor
        from public.stock_lots s where s.id = q.lot_id) l on true
$a$);

select pg_temp.patch('public.stock_valuation_v1(uuid,timestamptz)', $a$l.cost_state, l.total_cost_minor, l.quantity_received$a$,
  $a$l.cost_state, l.total_cost_minor - public.stock_lot_vat_after(l.id, v_at) as total_cost_minor, l.quantity_received$a$);

select pg_temp.patch('public.stock_trace_one(uuid,uuid)', $a$'total_cost_minor', l.total_cost_minor,
$a$, $a$'total_cost_minor', l.total_cost_minor,
               -- how much of it is VAT the business cannot deduct
               'vat_minor', (select coalesce(sum(c.amount_minor), 0) from public.stock_lot_vat_changes c where c.lot_id = l.id),
$a$);

select public.set_deskilo_schema_version(1482);
