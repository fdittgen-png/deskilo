-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_record_with_reason_v1(p_workspace_id uuid, p_request_id uuid, p_count_id uuid, p_scope jsonb, p_observed text, p_reason text, p_reason_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text := nullif(btrim(coalesce(p_reason_code, '')), '');
  v_result jsonb;
begin
  if v_code is not null and not public.feature_effective(p_workspace_id, 'stockCountReasons') then
    raise exception 'count reasons are off in this business' using errcode = 'DKG01';
  end if;
  v_result := public.stock_count_record_core(p_workspace_id, p_request_id, p_count_id, p_scope, p_observed, p_reason,
                                             public.stock_ops_actor(p_workspace_id));
  if v_code is not null then
    update public.stock_counts set reason_code = v_code
     where workspace_id = p_workspace_id and count_id = p_count_id and reason_code is distinct from v_code;
  end if;
  return v_result || jsonb_build_object('reason_code', v_code);
end;
$function$
