-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_param_finance(p_param text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p_param in ('vat_rate_id', 'supply_class', 'price_rounding', 'target_margin_bps',
                     'default_purchase_unit', 'default_purchase_factor_num', 'default_purchase_factor_den',
                     'default_sale_unit', 'default_sale_factor_num', 'default_sale_factor_den', 'default_sale_price_cents', 'default_purchase_vat_rate_id',
                     'default_receive_unit', 'default_receive_factor_num', 'default_receive_factor_den');
$function$
