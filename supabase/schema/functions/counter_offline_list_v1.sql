-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_offline_list_v1(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_sess public.counter_till_sessions;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to read the offline sales' using errcode = 'DKN01';
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not public.feature_effective(p_workspace_id, 'counterOfflineCash') then
    raise exception 'selling offline is off in this business' using errcode = 'DKG01';
  end if;
  select * into v_sess from public.counter_till_sessions s where s.id = p_session_id and s.workspace_id = p_workspace_id;
  if v_sess.id is null then
    raise exception 'not allowed to read the offline sales' using errcode = 'DKN01';
  end if;
  if not public.has_permission(p_workspace_id, 'viewFinances')
     and not (public.has_permission(p_workspace_id, 'issueInvoices') and v_sess.opened_by_member_id = v_me) then
    raise exception 'not allowed to read the offline sales' using errcode = 'DKN01';
  end if;
  return jsonb_build_object(
    'sales', coalesce((select jsonb_agg(jsonb_build_object('device_id', o.device_id, 'seq', o.seq, 'state', o.state, 'reason', o.reason, 'receipt_id', o.receipt_id,
                'number', o.number, 'total_minor', o.total_minor, 'cash_given_minor', o.cash_given_minor, 'change_minor', o.change_minor,
                'occurred_at', o.occurred_at, 'fiscal', 'not_signed') order by o.device_id, o.seq)
                from public.counter_offline_sales o where o.till_session_id = v_sess.id), '[]'::jsonb),
    'gaps', public.counter_offline_gap_list(v_sess.id));
end;
$function$
