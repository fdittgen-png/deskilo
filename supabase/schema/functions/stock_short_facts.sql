-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_short_facts(p_item uuid, p_place uuid, p_have numeric, p_asked numeric)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'item_id', p_item,
    'item', (select s.name from public.services s where s.id = p_item),
    'location_id', p_place,
    'place', (select coalesce(nullif(btrim(l.name), ''), l.code) from public.stock_locations l where l.id = p_place),
    'have', trim_scale(greatest(p_have, 0))::text,
    'asked', trim_scale(p_asked)::text);
$function$
