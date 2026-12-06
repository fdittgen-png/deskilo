-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.distribute_expense_once(p_workspace_id uuid, p_title text, p_amount_cents integer, p_method text, p_period text, p_shares jsonb, p_request_id uuid, p_source_event_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
begin
  -- who may, before the request is looked up
  perform public.issuing_member(p_workspace_id);
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'distribute_expense',
    md5(jsonb_build_array(auth.uid(), p_title, p_amount_cents, p_method, p_period, p_shares, p_source_event_id)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id',
    public.distribute_expense(p_workspace_id, p_title, p_amount_cents, p_method, p_period, p_shares, p_source_event_id)));
end;
$function$
