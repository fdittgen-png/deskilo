-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_claims_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_bal numeric;
  v_claim numeric;
  v_units text;
begin
  select b.quantity into v_bal from public.stock_balances b where b.id = new.id;
  if v_bal is null then return null; end if;
  select coalesce(sum(l.quantity), 0), string_agg(distinct u.code, ', ' order by u.code) into v_claim, v_units
    from public.stock_handling_unit_lines l
    join public.stock_handling_units u on u.workspace_id = l.workspace_id and u.id = l.unit_id
   where l.workspace_id = new.workspace_id and l.item_id = new.item_id and l.variant_id is not distinct from new.variant_id
     and l.lot_id is not distinct from new.lot_id and u.location_id = new.location_id and u.state = 'open';
  if v_claim > 0 and v_claim > v_bal then
    perform public.refuse('DKG03', jsonb_build_object('item_id', new.item_id, 'location_id', new.location_id, 'have', v_bal,
      'packed', v_claim, 'units', v_units), 'this stock is packed in a unit: move or unpack the unit');
  end if;
  return null;
end;
$function$
