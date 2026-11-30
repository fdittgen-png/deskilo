-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.prepare_usage_period_v1(p_workspace_id uuid, p_period text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_digest text;
  v_done jsonb;
  v_n int;
  v_result jsonb;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.* into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  if v_me.id is null then raise exception 'not a member'; end if;
  if p_period is null or p_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
    raise exception 'invalid period';
  end if;
  v_digest := md5(v_me.id::text || p_workspace_id::text || p_period);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'usage_prepare', v_digest);
  if v_done is not null then return v_done; end if;

  v_n := public.ensure_usage_records(p_workspace_id, p_period);
  v_result := jsonb_build_object('period', p_period, 'prepared', v_n);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'usage_prepare', v_digest, v_result);
end;
$function$
