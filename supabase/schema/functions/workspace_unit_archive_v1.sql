-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_unit_archive_v1(p_workspace_id uuid, p_request_id uuid, p_code text, p_archived boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.workspace_units;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'unitsOfMeasure', 'not allowed to maintain the units', 'the units of measure are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_code, '') || '|' || coalesce(p_archived::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'workspace_unit_archive', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.workspace_units where workspace_id = p_workspace_id and code = p_code for update;
  if v_row.id is null then
    perform public.stock_config_refuse('unit', 'unit_unknown');
  end if;
  update public.workspace_units set archived = coalesce(p_archived, true) where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('code', v_row.code, 'archived', v_row.archived);
  return public.request_finish(p_workspace_id, p_request_id, 'workspace_unit_archive', v_digest, v_out);
end;
$function$
