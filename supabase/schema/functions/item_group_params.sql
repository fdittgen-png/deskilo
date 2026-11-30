-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_params()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['tracking', 'shelf_life_days', 'inventory_unit', 'vat_rate_id', 'supply_class',
               'tag_mode', 'count_every_days', 'till_category', 'quick_key_colour', 'min_age', 'sold_by_weight',
               'weight_basis', 'deposit_item_id', 'deposit_minor', 'label_template', 'till_shows_stock',
               'default_purchase_unit', 'default_purchase_factor_num', 'default_purchase_factor_den',
               'price_rounding', 'target_margin_bps', 'reorder_point_default', 'reorder_quantity_default',
               'home_zone_id', 'default_sale_unit', 'default_sale_factor_num', 'default_sale_factor_den',
               'default_sale_price_cents', 'default_purchase_vat_rate_id', 'default_receive_unit', 'default_receive_factor_num',
               'default_receive_factor_den'];
$function$
