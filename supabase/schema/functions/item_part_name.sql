-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_part_name(p_item_id uuid, p_variant_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.name || coalesce(' ' || (select x.canonical from public.item_variants x where x.id = p_variant_id), '')
    from public.services s where s.id = p_item_id
$function$
