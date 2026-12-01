-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_save_v1(p_workspace_id uuid, p_request_id uuid, p_group_id uuid, p_expected_revision integer, p_body jsonb, p_apply boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_params jsonb;
  v_keys text[];
  v_k text;
  v_digest text;
  v_done jsonb;
  v_result jsonb;
begin
  v_me := public.item_group_actor(p_workspace_id);
  if p_group_id is null or p_expected_revision is null or p_expected_revision < 0
     or coalesce(jsonb_typeof(p_body), '') <> 'object' or (p_apply and p_request_id is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_params := coalesce(p_body -> 'parameters', '{}'::jsonb);
  if jsonb_typeof(v_params) <> 'object' then
    perform public.stock_config_refuse('parameters', 'malformed');
  end if;
  select coalesce(array_agg(k), array[]::text[]) into v_keys from jsonb_object_keys(v_params) k;
  foreach v_k in array v_keys loop
    if not (v_k = any (public.item_group_params())) then
      perform public.stock_config_refuse('parameters.' || v_k, 'unknown');
    end if;
    perform public.item_group_check_value(p_workspace_id, v_k, v_params -> v_k);
  end loop;
  perform public.item_group_finance_guard(p_workspace_id, v_keys);
  if not p_apply then
    begin
      v_result := public.item_group_save_core(p_workspace_id, v_me, null, p_group_id, p_expected_revision, p_body, v_params, true);
    exception when sqlstate 'DKGZZ' then
      get stacked diagnostics v_digest = pg_exception_detail;
      return v_digest::jsonb;
    end;
    return v_result;
  end if;
  v_digest := md5(jsonb_build_array(p_group_id, p_expected_revision, p_body)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'item_group_save', v_digest);
  if v_done is not null then return v_done; end if;
  v_result := public.item_group_save_core(p_workspace_id, v_me, p_request_id, p_group_id, p_expected_revision, p_body, v_params, false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'item_group_save', v_digest, v_result);
end;
$function$
