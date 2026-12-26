-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_line_parts(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_from uuid, p_quantity text, p_unit text, p_input jsonb, p_taken jsonb, p_below boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_parts jsonb;
begin
  if coalesce(p_quantity, '') ~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' then
    v_parts := public.sold_line_parts(p_workspace_id, p_item_id, p_variant_id, p_from, p_unit, p_quantity::numeric,
                                      public.counter_sale_day(p_workspace_id), p_taken, p_below);
  end if;
  return coalesce(v_parts, public.counter_goods_parts(p_workspace_id, p_item_id, p_variant_id, p_from, p_quantity, p_unit, p_input, p_taken, p_below));
end;
$function$
