-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_movements_reorder()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  v_from uuid;
  v_to uuid;
begin
  if not exists (select 1 from public.stock_reorder_points p where p.item_id = new.item_id and p.active) then
    return null;
  end if;
  v_from := public.stock_real_site(new.from_location_id);
  v_to := public.stock_real_site(new.to_location_id);
  if v_from is null and v_to is null then return null; end if;
  for r in select p.id from public.stock_reorder_points p
            where p.item_id = new.item_id and p.active
              and (p.variant_id is null or p.variant_id is not distinct from new.variant_id)
              and p.site_id in (v_from, v_to)
  loop
    perform public.stock_reorder_check(r.id);
  end loop;
  return null;
end;
$function$
