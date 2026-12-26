-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_is_composed(p_item_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.item_composition_in_use(p_item_id, null))
      or (exists (select 1 from public.item_variants x where x.item_id = p_item_id and x.active)
          and not exists (select 1 from public.item_variants x where x.item_id = p_item_id and x.active
                             and not exists (select 1 from public.item_composition_in_use(p_item_id, x.id))))
$function$
