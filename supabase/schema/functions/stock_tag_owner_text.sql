-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_tag_owner_text(t stock_tags)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case t.owner_kind
    when 'place' then 'place ' || (select l.code from public.stock_locations l where l.id = t.location_id)
    when 'item' then 'item ' || (select s.name from public.services s where s.id = t.item_id)
    when 'variant' then 'variant of ' || (select s.name from public.services s where s.id = t.item_id)
    when 'lot' then 'lot ' || coalesce((select nullif(x.lot_code, '') from public.stock_lots x where x.id = t.lot_id), '') || ' of '
                    || (select s.name from public.services s where s.id = t.item_id)
    when 'unit' then 'unit ' || t.unit_code || ' of ' || (select s.name from public.services s where s.id = t.item_id)
    else 'a piece of ' || (select s.name from public.services s where s.id = t.item_id) end;
$function$
