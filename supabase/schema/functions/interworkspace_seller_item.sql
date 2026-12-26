-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_seller_item(p_workspace_id uuid, p_customer uuid, p_code text)
 RETURNS TABLE(item_id uuid, variant_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with own as (
    select c.item_id, c.variant_id from public.item_codes c where c.workspace_id = p_workspace_id and c.code = btrim(p_code) limit 1
  ), theirs as (
    select distinct c.item_id, c.variant_id from public.customer_item_codes c
      join public.services s on s.id = c.item_id and s.active
      left join public.item_variants x on x.id = c.variant_id
     where c.workspace_id = p_workspace_id and c.customer_id = p_customer and c.active and c.kind in ('reference', 'barcode')
       and c.code = btrim(p_code) and (c.variant_id is null or x.active) and public.customer_item_codes_on(p_workspace_id)
  )
  select o.item_id, o.variant_id from own o
  union all
  select t.item_id, t.variant_id from theirs t where not exists (select 1 from own) and (select count(*) from theirs) = 1;
$function$
