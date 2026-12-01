-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unit_conversion_delete_v1(p_workspace_id uuid, p_request_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_n int;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'unitsOfMeasure', 'not allowed to maintain the units', 'the units of measure are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_from, '') || '|' || coalesce(p_to, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'unit_conversion_delete', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  delete from public.unit_conversions
   where workspace_id = p_workspace_id
     and ((from_unit = p_from and to_unit = p_to) or (from_unit = p_to and to_unit = p_from));
  get diagnostics v_n = row_count;
  if v_n = 0 then
    perform public.stock_config_refuse('conversion', 'conversion_unknown');
  end if;
  v_out := jsonb_build_object('from_unit', p_from, 'to_unit', p_to);
  return public.request_finish(p_workspace_id, p_request_id, 'unit_conversion_delete', v_digest, v_out);
end;
$function$
