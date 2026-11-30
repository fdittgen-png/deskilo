-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_movements_apply()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left numeric;
begin
  insert into public.stock_balances (workspace_id, item_id, variant_id, lot_id, location_id, quantity)
  values (new.workspace_id, new.item_id, new.variant_id, new.lot_id, new.from_location_id, -new.quantity),
         (new.workspace_id, new.item_id, new.variant_id, new.lot_id, new.to_location_id, new.quantity)
  on conflict (item_id, variant_id, lot_id, location_id)
  do update set quantity = public.stock_balances.quantity + excluded.quantity;

  if not public.stock_place_is_virtual(new.from_location_id) then
    select b.quantity into v_left from public.stock_balances b
     where b.item_id = new.item_id and b.variant_id is not distinct from new.variant_id
       and b.lot_id is not distinct from new.lot_id
       and b.location_id = new.from_location_id;
    if v_left < 0 and (coalesce((public.setting_value(new.workspace_id, 'stock.allow_negative') #>> '{}')::boolean, false) = false
                          or new.lot_id is not null
                          or exists (select 1 from public.services s where s.id = new.item_id and s.tracking <> 'none')) then
      raise exception 'not that much on hand at this place' using errcode = 'DKG03';
    end if;
  end if;

  if coalesce(current_setting('deskilo.stock_count_edit', true), '') <> 'on' then
    -- the mirror is not an edit of the count
    perform set_config('deskilo.stock_count_edit', 'on', true);
    update public.services s
       set stock = greatest(0, floor(coalesce((
             select sum(b.quantity) from public.stock_balances b
               join public.stock_locations l on l.id = b.location_id
               join public.stock_location_kinds k on k.key = l.kind
              where b.item_id = new.item_id and not k.virtual), 0)))::int
     where s.id = new.item_id;
    perform set_config('deskilo.stock_count_edit', '', true);
  end if;
  return null;
end;
$function$
