-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_handover_defaults(p_workspace_id uuid, p_order_type text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_order_type = 'return' or public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then '{}'::jsonb
    when p_order_type = 'retail' then '{"delivery_mode": "counter"}'::jsonb
    else jsonb_build_object('delivery_mode', public.setting_value_core(p_workspace_id, 'sales.default_delivery_mode'))
  end;
$function$
