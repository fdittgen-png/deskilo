-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_lot_vat(p_lot_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    select l.id, coalesce(l.happened_at, l.created_datetime) as happened, a.order_line_id, o.vat_rate_percent, l.workspace_id,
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
            or public.workspace_charges_vat_on(o.workspace_id, public.book_local_day(o.workspace_id, coalesce(h.happened_at, h.created_datetime)))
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
       and not public.workspace_charges_vat_on(me.workspace_id, public.book_local_day(me.workspace_id, me.happened))
  ), upto as (
    select coalesce(sum(g.net) filter (where (g.happened, g.id) < (me.happened, me.id)), 0) as before, max(me.net) as net
      from me cross join told t join goods g on t.by_bill or g.order_line_id = me.order_line_id
  )
  select coalesce((select (round((u.before + u.net) * t.vat / t.net) - round(u.before * t.vat / t.net))::bigint from upto u cross join told t), 0);
$function$
