-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_take_in_tree(p_workspace_id uuid, p_item_id uuid, p_root uuid, p_quantity numeric, p_variant_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(location_id uuid, lot_id uuid, quantity numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left numeric := p_quantity;
  r record;
  b record;
  v_take numeric;
  v_tracked boolean;
  v_today date := (public.business_now(p_workspace_id) at time zone coalesce(
    (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date;
  v_expired numeric;
begin
  for r in select * from public.stock_place_tree(p_workspace_id, p_root) loop
    exit when v_left <= 0;
    for b in
      select bal.lot_id as lot, bal.quantity as q
        from public.stock_balances bal left join public.stock_lots l on l.id = bal.lot_id
       where bal.workspace_id = p_workspace_id and bal.item_id = p_item_id and bal.location_id = r.id
         and bal.quantity > 0 and bal.variant_id is not distinct from p_variant_id
         and (l.id is null or l.expires_on is null or l.expires_on >= v_today)
       order by (bal.lot_id is not null), l.expires_on nulls last, l.created_datetime
    loop
      exit when v_left <= 0;
      v_take := least(b.q, v_left);
      location_id := r.id;
      lot_id := b.lot;
      quantity := v_take;
      return next;
      v_left := v_left - v_take;
    end loop;
  end loop;
  if v_left > 0 then
    select coalesce(sum(bal.quantity), 0) into v_expired
      from public.stock_balances bal join public.stock_lots l on l.id = bal.lot_id
     where bal.workspace_id = p_workspace_id and bal.item_id = p_item_id and bal.quantity > 0
       and bal.variant_id is not distinct from p_variant_id and l.expires_on < v_today
       and bal.location_id in (select t.id from public.stock_place_tree(p_workspace_id, p_root) t);
    if v_expired > 0 and v_expired >= v_left then
      raise exception 'what is left in the main store is past its date: % of % are there fit to sell', p_quantity - v_left, p_quantity
        using errcode = 'DKG15', detail = jsonb_build_object('scope', 'main_store', 'item_id', p_item_id,
                'held', (p_quantity - v_left)::text, 'asked', p_quantity::text)::text;
    end if;
    select (s.tracking <> 'none') into v_tracked from public.services s where s.id = p_item_id;
    if coalesce(v_tracked, false)
       or not coalesce((public.setting_value(p_workspace_id, 'stock.allow_negative') #>> '{}')::boolean, false) then
      raise exception 'not enough in the main store: % of % are there', p_quantity - v_left, p_quantity
        using errcode = 'DKG03', detail = jsonb_build_object('scope', 'main_store', 'item_id', p_item_id,
                'held', (p_quantity - v_left)::text, 'asked', p_quantity::text)::text;
    end if;
    location_id := p_root;
    lot_id := null;
    quantity := v_left;
    return next;
  end if;
end;
$function$
