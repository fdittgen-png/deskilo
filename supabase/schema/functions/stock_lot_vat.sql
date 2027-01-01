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
$function$
