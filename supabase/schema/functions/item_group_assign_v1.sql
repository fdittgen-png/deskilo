-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_assign_v1(p_workspace_id uuid, p_request_id uuid, p_item_id uuid, p_expected_revision integer, p_group_id uuid, p_apply boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_detail text;
  v_result jsonb;
begin
  v_me := public.item_group_actor(p_workspace_id);
  if p_item_id is null or p_expected_revision is null or (p_apply and p_request_id is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  if not p_apply then
    begin
      v_result := public.item_group_assign_core(p_workspace_id, v_me, null, p_item_id, p_expected_revision, p_group_id, true);
    exception when sqlstate 'DKGZZ' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return v_detail::jsonb;
    end;
    return v_result;
  end if;
  v_digest := md5(jsonb_build_array(p_item_id, p_expected_revision, p_group_id)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'item_group_assign', v_digest);
  if v_done is not null then return v_done; end if;
  v_result := public.item_group_assign_core(p_workspace_id, v_me, p_request_id, p_item_id, p_expected_revision, p_group_id, false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'item_group_assign', v_digest, v_result);
end;
$function$
