-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.services_units_known()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_col text;
  v_unit text;
  v_new jsonb := to_jsonb(new);
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_moved boolean := tg_op = 'UPDATE' and new.workspace_id is distinct from old.workspace_id;
begin
  foreach v_col in array array['inventory_unit', 'default_sale_unit', 'default_purchase_unit', 'default_receive_unit'] loop
    v_unit := v_new ->> v_col;
    continue when v_unit is null;
    continue when tg_op = 'UPDATE' and not v_moved and v_unit is not distinct from v_old ->> v_col;
    if not exists (select 1 from public.workspace_units u where u.workspace_id = new.workspace_id and u.code = v_unit and not u.archived) then
      perform public.stock_config_refuse(v_col, 'unit_unknown');
    end if;
  end loop;
  return new;
end;
$function$
