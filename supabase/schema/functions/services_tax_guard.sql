-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.services_tax_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_param text;
  v_costs boolean := false;
begin
  if new.vat_rate_id is not null and not exists (select 1 from public.vat_rates r where r.id = new.vat_rate_id and r.workspace_id = new.workspace_id) then
    perform public.stock_config_refuse('vat_rate_id', 'unknown_reference');
  end if;
  if new.default_purchase_vat_rate_id is not null
     and not exists (select 1 from public.vat_rates r where r.id = new.default_purchase_vat_rate_id and r.workspace_id = new.workspace_id) then
    perform public.stock_config_refuse('default_purchase_vat_rate_id', 'unknown_reference');
  end if;
  if auth.uid() is null or public.has_permission(new.workspace_id, 'viewFinances') then
    return new;
  end if;
  -- no finances: nothing that sets what the item costs, its own value or the one its group gives it
  if tg_op = 'INSERT' then
    v_costs := new.default_purchase_vat_rate_id is not null or new.default_receive_unit is not null
               or new.default_receive_factor_num is not null or new.default_receive_factor_den is not null;
  else
    v_costs := new.default_purchase_vat_rate_id is distinct from old.default_purchase_vat_rate_id
               or new.default_receive_unit is distinct from old.default_receive_unit
               or new.default_receive_factor_num is distinct from old.default_receive_factor_num
               or new.default_receive_factor_den is distinct from old.default_receive_factor_den;
  end if;
  if not v_costs and new.group_id is distinct from (case when tg_op = 'UPDATE' then old.group_id end) then
    foreach v_param in array array['default_purchase_vat_rate_id', 'default_receive_unit', 'default_receive_factor_num', 'default_receive_factor_den'] loop
      if (to_jsonb(new) -> v_param) in ('null'::jsonb) or to_jsonb(new) -> v_param is null then
        if public.item_chain_pick(public.item_group_levels(case when tg_op = 'UPDATE' then old.group_id end), v_param)
           is distinct from public.item_chain_pick(public.item_group_levels(new.group_id), v_param) then
          v_costs := true;
        end if;
      end if;
    end loop;
  end if;
  if v_costs then
    raise exception 'not allowed to change what an item costs' using errcode = 'DKN01';
  end if;
  return new;
end;
$function$
