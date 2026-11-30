-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_check_value(p_workspace_id uuid, p_param text, p_value jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_value is null or p_value = 'null'::jsonb then
    return;
  end if;
  if p_param = 'inventory_unit' and not exists (select 1 from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = p_value #>> '{}' and not u.archived) then
    perform public.stock_config_refuse(p_param, 'unit_unknown');
  elsif p_param = 'default_purchase_unit' and not exists (
      select 1 from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = p_value #>> '{}' and not u.archived) then
    perform public.stock_config_refuse(p_param, 'unit_unknown');
  elsif p_param in ('default_sale_unit', 'default_receive_unit') and not exists (
      select 1 from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = p_value #>> '{}' and not u.archived) then
    perform public.stock_config_refuse(p_param, 'unit_unknown');
  elsif p_param = 'default_sale_price_cents' and ((p_value #>> '{}') !~ '^[0-9]{1,10}$' or (p_value #>> '{}')::bigint > 2000000000) then
    perform public.stock_config_refuse(p_param, 'price_invalid');
  elsif p_param in ('vat_rate_id', 'default_purchase_vat_rate_id') and not exists (
      select 1 from public.vat_rates r where r.id = (p_value #>> '{}')::uuid and r.workspace_id = p_workspace_id and r.active) then
    perform public.stock_config_refuse(p_param, 'vat_rate_unknown');
  elsif p_param = 'home_zone_id' and not exists (
      select 1 from public.stock_locations l where l.id = (p_value #>> '{}')::uuid and l.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse(p_param, 'place_unknown');
  elsif p_param = 'deposit_item_id' and not exists (
      select 1 from public.services v where v.id = (p_value #>> '{}')::uuid and v.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse(p_param, 'item_unknown');
  end if;
exception when invalid_text_representation or numeric_value_out_of_range or invalid_parameter_value then
  perform public.stock_config_refuse(p_param, 'malformed');
end;
$function$
