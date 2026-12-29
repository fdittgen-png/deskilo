-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_variant_named(p_item uuid, p_name text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when count(*) = 1 then (array_agg(x.id))[1] end from public.item_variants x
   where x.item_id = p_item and x.active and public.stock_variant_label(x.id) = p_name;
$function$
