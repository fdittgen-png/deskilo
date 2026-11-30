-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_unit_save_v1(p_workspace_id uuid, p_request_id uuid, p_unit jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_code text := p_unit ->> 'code';
  v_row public.workspace_units;
  v_new boolean;
  v_num bigint;
  v_den bigint;
  v_g bigint;
  v_dim text;
  v_label text;
  v_ece text;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'unitsOfMeasure', 'not allowed to maintain the units', 'the units of measure are off');
  if jsonb_typeof(p_unit) <> 'object' or coalesce(v_code, '') !~ '^[a-z][a-z0-9_]{0,19}$' then
    perform public.stock_config_refuse('code', 'code_malformed');
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_unit::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'workspace_unit_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.workspace_units where workspace_id = p_workspace_id and code = v_code for update;
  v_new := v_row.id is null;
  -- the fields as given, or as they were
  v_label := case when p_unit ? 'label' then nullif(btrim(p_unit ->> 'label'), '') else v_row.label end;
  v_dim := coalesce(p_unit ->> 'dimension', v_row.dimension);
  v_ece := case when p_unit ? 'un_ece_code' then nullif(btrim(p_unit ->> 'un_ece_code'), '') else v_row.un_ece_code end;
  v_num := coalesce(case when p_unit ? 'factor_num' then (p_unit ->> 'factor_num')::bigint end, v_row.factor_num);
  v_den := coalesce(case when p_unit ? 'factor_den' then (p_unit ->> 'factor_den')::bigint end, v_row.factor_den, 1);
  if v_dim is null or v_dim not in ('count', 'mass', 'volume', 'length', 'area', 'time', 'package') then
    perform public.stock_config_refuse('dimension', 'dimension_invalid');
  end if;
  if v_num is null or v_num <= 0 or v_den <= 0 then
    perform public.stock_config_refuse('factor', 'factor_invalid');
  end if;
  v_g := gcd(v_num, v_den);
  v_num := v_num / v_g;
  v_den := v_den / v_g;
  -- one code, one meaning: a code an item already uses for its own packaging (a box of 6) is not given to a unit of the business
  if v_new and exists (select 1 from public.item_units iu where iu.workspace_id = p_workspace_id and iu.unit = v_code) then
    perform public.stock_config_refuse('code', 'code_duplicate');
  end if;
  if v_new and v_label is null then
    perform public.stock_config_refuse('label', 'label_required');
  end if;
  if v_label is not null and char_length(v_label) > 40 then
    perform public.stock_config_refuse('label', 'too_long');
  end if;
  if v_ece is not null and (v_ece !~ '^[A-Z0-9]{2,3}$'
     or (v_ece is distinct from v_row.un_ece_code and not public.unece_unit_known(v_ece))) then
    perform public.stock_config_refuse('un_ece_code', 'ece_invalid');
  end if;
  if v_new then
    insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den, un_ece_code, sort_order)
    values (p_workspace_id, v_code, v_label, v_dim, v_num, v_den, v_ece, coalesce((p_unit ->> 'sort_order')::int, 1000))
    returning * into v_row;
  else
    -- the guard refuses a fixed or used dimension and factor
    update public.workspace_units
       set label = v_label, dimension = v_dim, factor_num = v_num, factor_den = v_den, un_ece_code = v_ece,
           sort_order = coalesce((p_unit ->> 'sort_order')::int, sort_order)
     where id = v_row.id
    returning * into v_row;
  end if;
  v_out := jsonb_build_object('code', v_row.code, 'label', v_row.label, 'dimension', v_row.dimension,
                              'factor_num', v_row.factor_num, 'factor_den', v_row.factor_den,
                              'un_ece_code', v_row.un_ece_code, 'built_in', v_row.built_in,
                              'archived', v_row.archived, 'sort_order', v_row.sort_order);
  return public.request_finish(p_workspace_id, p_request_id, 'workspace_unit_save', v_digest, v_out);
end;
$function$
