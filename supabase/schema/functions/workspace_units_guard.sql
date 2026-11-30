-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_units_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    perform public.stock_config_refuse('unit', 'unit_fixed');
  end if;
  if new.workspace_id <> old.workspace_id or new.code <> old.code or new.built_in <> old.built_in then
    perform public.stock_config_refuse('code', 'unit_fixed');
  end if;
  if (new.dimension, new.factor_num, new.factor_den) is distinct from (old.dimension, old.factor_num, old.factor_den) then
    if old.built_in then
      perform public.stock_config_refuse('factor', 'registry_unit');
    end if;
    if public.workspace_unit_uses(old.workspace_id, old.code) > 0 then
      perform public.stock_config_refuse('factor', 'unit_in_use');
    end if;
  end if;
  if new.archived and not old.archived and public.workspace_unit_uses(old.workspace_id, old.code) > 0 then
    perform public.stock_config_refuse('archived', 'unit_in_use');
  end if;
  return new;
end;
$function$
