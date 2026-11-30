-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_apply_stored(p_item_id uuid, p_param text, p_value jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.services;
  v_text text := p_value #>> '{}';
  v_dim_old text;
  v_dim_new text;
begin
  select * into s from public.services where id = p_item_id for update;
  if p_param = 'tracking' then
    if v_text = s.tracking then return null; end if;
    if exists (select 1 from public.stock_movements m where m.item_id = s.id) then return 'has_movements'; end if;
    if public.item_effective_core(s.id) #>> '{parameters,tag_mode,value}' = 'per_unit' and v_text <> 'serial' then
      return 'per_unit_needs_serial';
    end if;
    perform set_config('deskilo.item_groups_writing', 'on', true);
    update public.services set tracking = v_text, stock_revision = stock_revision + 1 where id = s.id;
  elsif p_param = 'inventory_unit' then
    if v_text = s.inventory_unit then return null; end if;
    if exists (select 1 from public.stock_movements m where m.item_id = s.id) then return 'has_movements'; end if;
    if exists (select 1 from public.item_units u where u.item_id = s.id) then
      select dimension into v_dim_old from public.workspace_units where workspace_id = s.workspace_id and code = s.inventory_unit;
      select dimension into v_dim_new from public.workspace_units where workspace_id = s.workspace_id and code = v_text;
      if v_dim_old is distinct from v_dim_new then return 'dimension_mismatch'; end if;
    end if;
    perform set_config('deskilo.item_groups_writing', 'on', true);
    update public.services set inventory_unit = v_text, stock_revision = stock_revision + 1 where id = s.id;
  elsif p_param = 'shelf_life_days' then
    if v_text::int is not distinct from s.shelf_life_days then return null; end if;
    perform set_config('deskilo.item_groups_writing', 'on', true);
    update public.services set shelf_life_days = v_text::int, stock_revision = stock_revision + 1 where id = s.id;
  elsif p_param = 'vat_rate_id' then
    if v_text::uuid is not distinct from s.vat_rate_id then return null; end if;
    perform set_config('deskilo.item_groups_writing', 'on', true);
    update public.services set vat_rate_id = v_text::uuid, stock_revision = stock_revision + 1 where id = s.id;
  elsif p_param = 'supply_class' then
    if v_text = s.supply_class then return null; end if;
    perform set_config('deskilo.item_groups_writing', 'on', true);
    update public.services set supply_class = v_text, stock_revision = stock_revision + 1 where id = s.id;
  else
    return 'unknown_parameter';
  end if;
  perform set_config('deskilo.item_groups_writing', 'off', true);
  return null;
end;
$function$
