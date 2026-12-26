-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_parts_of(p_item_id uuid, p_variant_id uuid, p_quantity numeric)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric, composition_id uuid, composition_revision integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from public.item_parts_of(p_item_id, p_variant_id, p_quantity, null::date)
$function$

CREATE OR REPLACE FUNCTION public.item_parts_of(p_item_id uuid, p_variant_id uuid, p_quantity numeric, p_day date)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric, composition_id uuid, composition_revision integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.item_id, o.variant_id, round(o.quantity * p_quantity, 6), c.id, c.revision
    from public.item_parts_of_one(p_item_id, p_variant_id, p_day) o
    left join public.item_composition_in_use(p_item_id, p_variant_id, p_day) c on true
   order by o.item_id, o.variant_id nulls first
$function$
