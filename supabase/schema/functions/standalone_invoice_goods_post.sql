-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.standalone_invoice_goods_post(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_code text;
  v_from uuid;
  v_to uuid;
  l jsonb;
  v_idx integer := 0;
  v_count integer := 0;
  v_item public.services;
  v_var uuid;
  v_lot uuid;
  v_qty numeric;
  v_inv_qty numeric;
  v_unit text;
  v_line_id text;
  v_units jsonb;
  v_base jsonb;
  v_parts jsonb;
  t record;
  v_state text;
  v_detail text;
  v_fact text;
  v_hint text;
  v_again text[];
begin
  select * into v_inv from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_inv.id is null
     or not exists (select 1 from jsonb_array_elements(v_inv.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'goods_off';
  end if;
  -- goods the customer kept from a cancelled invoice are on this one: they leave no shelf a second time
  v_again := public.invoice_goods_again(p_workspace_id, p_actor, p_invoice_id);
  -- #4561: with goods delivered on a delivery of their own, the issue takes nothing out
  if public.feature_effective(p_workspace_id, 'goodsDelivery') then
    return 0;
  end if;
  -- the place the business sells from: a place that holds stock and is in use
  select p.place_id, p.problem into v_from, v_code from public.invoice_sale_place(p_workspace_id) p;
  v_to := public.stock_place(p_workspace_id, 'customer');
  if v_from is null or v_to is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
  end if;
  -- every item of the invoice and what it is made of locked first, in id order: opposing requests cannot deadlock
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x #>> '{stock,item_id}', 'variant_id', x #>> '{stock,variant_id}'))
      from jsonb_array_elements(v_inv.lines) x where x ->> 'supply' = 'goods'), public.workspace_today(p_workspace_id));
  perform set_config('deskilo.invoice_links', 'on', true);
  for l in select e from jsonb_array_elements(v_inv.lines) e loop
    v_idx := v_idx + 1;
    continue when coalesce(l ->> 'supply', '') <> 'goods' or l #>> '{commercial,line_id}' = any (v_again);
    select * into v_item from public.services
     where id = (l #>> '{stock,item_id}')::uuid and workspace_id = p_workspace_id;
    v_var := nullif(l #>> '{stock,variant_id}', '')::uuid;
    v_lot := nullif(l #>> '{stock,lot_id}', '')::uuid;
    v_units := l #> '{stock,units}';
    v_qty := (l #>> '{commercial,quantity}')::numeric;
    v_unit := nullif(l #>> '{commercial,unit,code}', '');
    v_line_id := l #>> '{commercial,line_id}';
    v_base := jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', v_var, 'from', v_from,
                                                   'to', v_to, 'invoice_line_id', v_line_id));
    begin
      v_parts := '[]'::jsonb;
      if exists (select 1 from public.item_composition_in_use(v_item.id, v_var, public.workspace_today(p_workspace_id))) then
        -- made of others: its components leave, all or none
        select coalesce(jsonb_agg(v_base - 'variant_id' || c.value order by c.ordinality), '[]'::jsonb) into v_parts
          from jsonb_array_elements(public.sold_line_parts(p_workspace_id, v_item.id, v_var, v_from, v_unit, v_qty,
                 public.workspace_today(p_workspace_id))) with ordinality c;
      elsif v_item.tracking = 'none' or v_lot is not null then
        v_parts := jsonb_build_array(v_base || jsonb_strip_nulls(jsonb_build_object(
          'lot_id', v_lot, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit, 'units', v_units)));
      else
        v_inv_qty := public.stock_to_inventory(v_item.id, v_unit, v_qty);
        if jsonb_typeof(v_units) = 'array' then
          -- the pieces named: each part is the lot its pieces carry
          if jsonb_array_length(v_units) <> v_inv_qty then
            raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_pieces';
          end if;
          select coalesce(jsonb_agg(v_base || jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text,
                                    'unit', v_item.inventory_unit, 'units', g.units) order by g.first), '[]'::jsonb),
                 bool_or(g.lot_id is null)
            into v_parts, v_fact
            from (select p.lot_id, count(*) n, jsonb_agg(u.value order by u.o) units, min(u.o) first
                    from jsonb_array_elements(v_units) with ordinality u (value, o)
                    left join lateral (
                      select tu.lot_id from public.stock_tagged_units tu
                       where tu.workspace_id = p_workspace_id and tu.item_id = v_item.id
                         and tu.id = coalesce(
                               case when coalesce(u.value ->> 'piece_id', '') <> '' then (u.value ->> 'piece_id')::uuid end,
                               (select tg.piece_id from public.stock_tags tg
                                 where tg.workspace_id = p_workspace_id and tg.state = 'active' and tg.owner_kind = 'piece'
                                   and tg.code = public.stock_tag_normalize(u.value ->> 'tag')))) p on true
                   group by p.lot_id) g;
          if v_fact::boolean then
            raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_pieces';
          end if;
        else
          -- the stock path's own choice: the earliest expiry first, a part per lot
          for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from, v_inv_qty, v_var) loop
            if t.lot_id is null then
              raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_not_enough';
            end if;
            v_parts := v_parts || jsonb_build_array(v_base || jsonb_build_object(
              'lot_id', t.lot_id, 'quantity', trim_scale(t.quantity)::text, 'unit', v_item.inventory_unit));
          end loop;
        end if;
      end if;
      perform public.stock_apply_lines(p_workspace_id, p_actor,
        md5('invoice_sale:' || p_invoice_id::text || ':' || v_line_id)::uuid, v_parts, 'sale', public.business_now(p_workspace_id),
        jsonb_build_object('invoice_id', p_invoice_id), 'generic');
    -- the refusals the stock path names; anything else is a fault and stops the issue
    exception when sqlstate 'DKI01' or sqlstate 'DKG02' or sqlstate 'DKG03' or sqlstate 'DKG04' or sqlstate 'DKG05' or sqlstate 'DKG06'
              or sqlstate 'DKG07' or sqlstate 'DKG11' or sqlstate 'DKG12' or sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25'
              or sqlstate 'DKG26' then
      get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail,
        v_hint = pg_exception_hint;
      if v_state = 'DKI01' then
        raise;
      end if;
      v_fact := case
        when v_state = 'DKG03' then 'stock_not_enough'
        when v_state in ('DKG22', 'DKG23', 'DKG25', 'DKG26') then 'stock_pieces'
        when v_state = 'DKG06' then 'stock_lot'
        when v_state = 'DKG12' then 'variant'
        when v_state = 'DKG02' then 'unit'
        when v_state = 'DKG11' and coalesce(v_detail, '') like '%lot_expired%' then 'stock_lot_expired'
        when v_state = 'DKG11' and coalesce(v_detail, '') like '%units%' then 'stock_pieces'
        when v_state in ('DKG04', 'DKG05', 'DKG07', 'DKG11') then 'stock'
        end;
      if v_fact is null then
        raise;
      end if;
      if v_hint <> '' then
        -- the component that stopped the line, by its name
        raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_' || v_fact, hint = v_hint;
      end if;
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_' || v_fact;
    end;
    v_count := v_count + 1;
  end loop;
  perform set_config('deskilo.invoice_links', 'off', true);
  -- #4436: what the lines took is frozen with the invoice
  perform public.invoice_goods_tracks_freeze(p_workspace_id, p_invoice_id);
  return v_count;
end
$function$
