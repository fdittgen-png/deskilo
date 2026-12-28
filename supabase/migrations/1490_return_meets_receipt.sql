-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: compatible
--
-- The buyer of a linked order books a delivery and refuses goods, and at the same moment the seller takes them back to send others.
-- Whichever of the two is written first, the buyer's order is open again for those goods. Before, a return that came while the receipt
-- was being written read the order as not received yet and left it out, and the order stayed complete.

-- Writes on the lines of a linked purchase order how much of the refused goods comes again, as the seller's deliveries say now, and
-- opens or completes the order by it. Never below what already arrived in their place; an order that is closed or cancelled stays, and
-- so does one whose seller cancelled: complete it could not follow, and the buyer is asked just that.
--
-- The order is held by its id alone, and only then is it read whether it takes part: a condition in the statement that holds it would
-- be judged on the order as it was before a receipt still being written, and the order would be left out without waiting for it.
-- What is held, in this sequence: the seller's side holds the pair of businesses, its own documents, items and movements, then the
-- purchase order, then its lines. A receipt holds the purchase order, then its lines, and nothing of the seller. So one waits for the
-- other and never both.
-- restates 1486
create or replace function public.interworkspace_replaced_settle(p_order public.interworkspace_orders)
returns void language plpgsql security definer set search_path = '' as $fn$
begin
  perform 1 from public.purchase_orders p where p.id = p_order.purchase_order_id for update;
  if not exists (select 1 from public.purchase_orders p
                  where p.id = p_order.purchase_order_id and p.state in ('partly_received', 'received') and p.closed_at is null)
     or exists (select 1 from public.customer_orders s where s.id = p_order.sales_order_id and s.status = 'cancelled') then
    return;
  end if;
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

-- Orders in which the two missed each other before are put right once; every other order stays as it is.
do $do$
begin
  perform public.interworkspace_replaced_settle(o) from public.interworkspace_orders o where public.interworkspace_tells(o);
end $do$;

select public.set_deskilo_schema_version(1490);
