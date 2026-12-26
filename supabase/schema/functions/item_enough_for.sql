-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_enough_for(p_item_id uuid, p_variant_id uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_enough numeric;
begin
  select min(floor(h.held / o.quantity)
             + case when round((floor(h.held / o.quantity) + 1) * o.quantity, 6) <= h.held then 1 else 0 end)
    into v_enough
    from public.item_parts_of_one(p_item_id, p_variant_id) o
   cross join lateral (
     select coalesce(sum(b.quantity), 0) as held
       from public.stock_balances b
       join public.stock_locations l on l.id = b.location_id
       join public.stock_location_kinds k on k.key = l.kind
      where b.item_id = o.item_id and b.variant_id is not distinct from o.variant_id and not k.virtual) h;
  return greatest(v_enough, 0)::bigint;
exception when sqlstate 'DKG02' then
  return null;
end;
$function$
