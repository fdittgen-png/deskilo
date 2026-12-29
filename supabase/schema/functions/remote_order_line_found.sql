-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_line_found(p_workspace_id uuid, p_customer uuid, p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('id', p_line ->> 'id', 'item_id', f.item_id, 'variant_id', case when not p_line ? 'code_of_item' then f.variant_id end,
      'why', to_jsonb(array_remove(array[
        case when s.id is null then case when p_line -> 'several_codes' is not null
               or (select count(distinct (c.item_id, c.variant_id)) from public.customer_item_codes c
                    where c.workspace_id = p_workspace_id and c.customer_id = p_customer and c.active and c.code = btrim(k.code)) > 1 then 'several_items' else 'no_item' end
             when (f.variant_id is null or p_line ? 'code_of_item') and public.item_has_variants(s.id) then 'variant_missing' end,
        case when not public.remote_order_unit_known(p_workspace_id, f.item_id, p_line #>> '{unit,code}') then 'unit_unknown' end], null))))
    from (select public.remote_order_line_code(p_workspace_id, p_customer, p_line) as code) k
    left join lateral public.interworkspace_seller_item(p_workspace_id, p_customer, k.code) f on true
    left join public.services s on s.id = f.item_id and s.active
$function$
