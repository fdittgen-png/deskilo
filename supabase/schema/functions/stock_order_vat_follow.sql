-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_order_vat_follow(p_order_id uuid, p_day date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
