-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_unit_values(p_item_id uuid)
 RETURNS TABLE(sale_unit text, sale_num bigint, sale_den bigint, sale_price bigint, purchase_unit text, purchase_num bigint, purchase_den bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(s.default_sale_unit, n.default_sale_unit, q.default_sale_unit),
         coalesce(s.default_sale_factor_num, n.default_sale_factor_num, q.default_sale_factor_num),
         coalesce(s.default_sale_factor_den, n.default_sale_factor_den, q.default_sale_factor_den),
         coalesce(s.default_sale_price_cents, n.default_sale_price_cents, q.default_sale_price_cents),
         coalesce(s.default_purchase_unit, n.default_purchase_unit, q.default_purchase_unit),
         coalesce(s.default_purchase_factor_num, n.default_purchase_factor_num, q.default_purchase_factor_num),
         coalesce(s.default_purchase_factor_den, n.default_purchase_factor_den, q.default_purchase_factor_den)
    from public.services s
    left join public.item_groups n on n.id = s.group_id
    left join public.item_groups q on q.id = n.parent_id
   where s.id = p_item_id;
$function$
