-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (apply_stock_on_confirm restated whole from its snapshot; no row changes)
--
-- #4904 -- a product a member consumes and is billed for on their monthly bill (a confirmed service_charge on a stockable
-- item) already leaves the stock, traced to its event and refused as the till refuses (stock.allow_negative). It always
-- left MAIN, while an invoice's goods leave the place the business sells from (stock.invoice_sale_place, MAIN unless
-- chosen). The member's bill is invoiced like any other, so its goods now leave that same place, with the places inside
-- it; a place that is not one to sell from refuses the confirmation as an invoice is refused (DKI01 stock_sale_place).
-- Decision recorded on #4904: no setting of its own, the invoice's place is the bill's.

-- restates 0747: 6 of 89 lines change (against the replayed snapshot, which carries every patch since 0747)
create or replace function public.apply_stock_on_confirm()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_supply jsonb;
  v_service_id uuid;
  v_qty int;
  v_ledger boolean;
  v_unit text;
  v_main uuid;
  v_part int := 0;
  v_left numeric;
  t record;
begin
  if new.status <> 'confirmed' or old.status = 'confirmed' then return new; end if;
  v_ledger := public.feature_effective(new.workspace_id, 'stockManagement');
  if new.type = 'expense' and new.payload ? 'supply' then
    v_supply := new.payload -> 'supply';
    v_qty := coalesce((v_supply ->> 'quantity')::int, 0);
    v_service_id := nullif(v_supply ->> 'service_id', '')::uuid;
    if v_service_id is null then
      select id into v_service_id from public.services
        where workspace_id = new.workspace_id
          and lower(name) = lower(v_supply ->> 'name')
        limit 1;
    end if;
    if v_service_id is null then
      insert into public.services (workspace_id, name, price_cents, active, stock, purchasable, stockable)
      values (new.workspace_id, v_supply ->> 'name',
              coalesce((v_supply ->> 'unit_price_cents')::int, 0), true,
              case when v_ledger or public.stock_initialized(new.workspace_id) then 0 else v_qty end, true, true)
      returning id into v_service_id;
    elsif v_ledger then
      update public.services
         set active = true, purchasable = true, stockable = true,
             price_cents = coalesce((v_supply ->> 'unit_price_cents')::int, price_cents)
       where id = v_service_id;
    else
      update public.services
         set stock = case when public.stock_initialized(new.workspace_id) then stock else coalesce(stock, 0) + v_qty end,
             active = true,
             price_cents = coalesce((v_supply ->> 'unit_price_cents')::int, price_cents)
       where id = v_service_id;
    end if;
    if v_ledger and v_qty > 0 then
      select inventory_unit into v_unit from public.services where id = v_service_id;
      perform public.stock_apply_lines(new.workspace_id, new.actor_member_id, new.id, jsonb_build_array(jsonb_build_object(
          'item_id', v_service_id, 'from', public.stock_place(new.workspace_id, 'supplier'), 'to', public.stock_place(new.workspace_id, 'warehouse'),
          'quantity', v_qty::text)), 'receipt', now(), jsonb_build_object('event_id', new.id), 'bridge');
    end if;
    update public.events
       set payload = payload || jsonb_build_object('supply',
             v_supply || jsonb_build_object('service_id', v_service_id))
     where id = new.id;
  elsif new.type = 'service_charge' then
    v_service_id := nullif(new.payload ->> 'service_id', '')::uuid;
    v_qty := coalesce((new.payload ->> 'quantity')::int, 0);
    if v_ledger and exists (select 1 from public.services s where s.id = v_service_id and s.stockable) then
      select inventory_unit into v_unit from public.services where id = v_service_id;
      if exists (select 1 from public.item_variants x where x.item_id = v_service_id and x.active) then
        raise exception 'this item has variants: the sale must name its variant' using errcode = 'DKG12';
      end if;
      -- #4904: from the place the business sells from, as an invoice (MAIN unless chosen)
      select p.place_id into v_main from public.invoice_sale_place(new.workspace_id) p;
      if v_main is null then
        raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
      end if;
      -- exactly what the charge says, from that place and the places inside it: less
      -- there refuses the confirmation (DKG03, naming what is there), never clips.
      -- The item is locked first, as every stock command does (no deadlock with a return)
      perform 1 from public.services s where s.id = v_service_id for update;
      perform public.stock_apply_lines(new.workspace_id, new.actor_member_id, new.id, coalesce((
          select jsonb_agg(jsonb_build_object('item_id', v_service_id, 'lot_id', x.lot_id, 'from', x.location_id,
                                              'to', public.stock_place(new.workspace_id, 'customer'), 'quantity', x.quantity::text, 'expired_ack', true))
            from public.stock_take_in_tree(new.workspace_id, v_service_id, v_main, v_qty) x), '[]'::jsonb),
        'sale', now(), jsonb_build_object('event_id', new.id), 'bridge');
    elsif not v_ledger then
      update public.services
         set stock = case when public.stock_initialized(new.workspace_id) then stock else greatest(0, stock - v_qty) end
       where id = v_service_id
         and stock is not null;
    end if;
  end if;
  return new;
end;
$function$;

-- a trigger function: no client calls it (as 0747)
revoke execute on function public.apply_stock_on_confirm() from public, anon;

select public.set_deskilo_schema_version(1183);
