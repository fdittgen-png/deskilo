-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_credit_goods_json(p_credit_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
