-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unit_conversion_save_v1(p_workspace_id uuid, p_request_id uuid, p_conversion jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_from text := p_conversion ->> 'from_unit';
  v_to text := p_conversion ->> 'to_unit';
  v_num bigint;
  v_den bigint;
  v_g bigint;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'unitsOfMeasure', 'not allowed to maintain the units', 'the units of measure are off');
  if jsonb_typeof(p_conversion) <> 'object' then
    perform public.stock_config_refuse('conversion', 'unit_unknown');
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_conversion::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'unit_conversion_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = v_from) then
    perform public.stock_config_refuse('from_unit', 'unit_unknown');
  end if;
  if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = v_to) then
    perform public.stock_config_refuse('to_unit', 'unit_unknown');
  end if;
  if v_from = v_to then
    perform public.stock_config_refuse('to_unit', 'conversion_same_unit');
  end if;
  if exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code in (v_from, v_to) and dimension = 'package') then
    perform public.stock_config_refuse('from_unit', 'package_unit');
  end if;
  if coalesce(p_conversion ->> 'factor_num', '') !~ '^[0-9]{1,15}$' or coalesce(p_conversion ->> 'factor_den', '1') !~ '^[0-9]{1,15}$' then
    perform public.stock_config_refuse('factor', 'factor_invalid');
  end if;
  v_num := (p_conversion ->> 'factor_num')::bigint;
  v_den := coalesce((p_conversion ->> 'factor_den')::bigint, 1);
  if v_num <= 0 or v_den <= 0 then
    perform public.stock_config_refuse('factor', 'factor_invalid');
  end if;
  v_g := gcd(v_num, v_den);
  v_num := v_num / v_g;
  v_den := v_den / v_g;
  -- one definition per pair: the one that was, either way round, is replaced
  delete from public.unit_conversions
   where workspace_id = p_workspace_id
     and ((from_unit = v_from and to_unit = v_to) or (from_unit = v_to and to_unit = v_from));
  insert into public.unit_conversions (workspace_id, from_unit, to_unit, factor_num, factor_den, authored)
  values (p_workspace_id, v_from, v_to, v_num, v_den, true);
  v_out := jsonb_build_object('from_unit', v_from, 'to_unit', v_to, 'factor_num', v_num, 'factor_den', v_den);
  return public.request_finish(p_workspace_id, p_request_id, 'unit_conversion_save', v_digest, v_out);
end;
$function$
