-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_unit_convert(p_workspace_id uuid, p_quantity text, p_from text, p_to text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_num bigint;
  v_den bigint;
  v_qty numeric;
  v_out numeric;
begin
  if not public.is_member_of(p_workspace_id) then
    raise exception 'not allowed to read the units of this business' using errcode = 'DKN01';
  end if;
  if coalesce(p_quantity, '') !~ '^-?[0-9]{1,12}(\.[0-9]{1,6})?$' then
    perform public.stock_config_refuse('quantity', 'out_of_range');
  end if;
  if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = p_from)
     or not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = p_to) then
    perform public.stock_config_refuse('unit', 'unit_unknown');
  end if;
  select f.num, f.den into v_num, v_den from public.unit_factor(p_workspace_id, null, p_from, p_to) f;
  if v_num is null then
    perform public.stock_config_refuse('unit', 'dimension_mismatch');
  end if;
  v_qty := p_quantity::numeric;
  v_out := (v_qty * v_num) / v_den;
  if v_out <> round(v_out, 6) then
    perform public.stock_config_refuse('quantity', 'inexact');
  end if;
  return trim_scale(round(v_out, 6))::text;
end;
$function$
