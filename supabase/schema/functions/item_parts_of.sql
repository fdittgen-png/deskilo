-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_parts_of(p_item_id uuid, p_variant_id uuid, p_quantity numeric)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric, composition_id uuid, composition_revision integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from public.item_parts_on_day(p_item_id, p_variant_id, p_quantity, null)
$function$
