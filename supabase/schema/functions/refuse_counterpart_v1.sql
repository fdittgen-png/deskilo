-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_counterpart_v1(p_workspace_id uuid, p_id uuid, p_version integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_got record;
  v_row public.interworkspace_orders;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if auth.uid() is null then raise exception 'a proposal is answered by whoever writes such orders' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then
    raise exception 'a proposal is answered in the app by whoever writes such orders' using errcode = 'DKN01';
  end if;
  v_got := public.interworkspace_received(p_workspace_id, p_id);
  v_row := v_got.found_order;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
  if char_length(v_reason) not between 1 and 500 then
    raise exception 'sending a proposal back needs a reason' using errcode = 'DKQ06', detail = 'reason';
  end if;
  if v_row.version is distinct from p_version then
    raise exception 'the proposal changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if v_row.state = 'refused' and v_row.answered_request_id = p_request_id then
    return jsonb_build_object('id', v_row.id, 'state', 'refused', 'version', v_row.version);
  end if;
  if v_row.state in ('linked', 'refused') then raise exception 'the proposal was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(v_row) then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  update public.interworkspace_orders set state = 'refused', reason = v_reason, answered_by = v_got.me, answered_at = public.business_now(p_workspace_id),
    answered_request_id = p_request_id where id = v_row.id;
  return jsonb_build_object('id', v_row.id, 'state', 'refused', 'version', v_row.version);
end;
$function$
