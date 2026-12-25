-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_second_person(p_workspace_id uuid, p_member_id uuid, p_action text, p_subject_id uuid, p_request_id uuid, p_amount_minor bigint, p_measured_minor bigint, p_approval_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key text := case p_action when 'refund' then 'counter.refund_second_person' else 'counter.difference_second_person' end;
  v_mode text := public.setting_value(p_workspace_id, v_key) #>> '{}';
  v_limit bigint := case when v_mode = 'above' then (public.setting_value(p_workspace_id, v_key || '_limit_minor') #>> '{}')::bigint end;
  v_approver uuid;
begin
  if v_mode is null or v_mode = 'off' or p_measured_minor = 0 or abs(p_measured_minor) <= v_limit then
    return '{}'::jsonb;
  end if;
  -- the update holds the row: a second request with the same approval waits here and then finds it used
  update public.counter_second_person_approvals a set used_at = now()
   where a.id = p_approval_id and a.workspace_id = p_workspace_id and a.outcome = 'approved' and a.used_at is null
     and a.decided_at > now() - make_interval(mins => (public.setting_value(null, 'security.till_approval_minutes') #>> '{}')::int)
     and a.action = p_action and coalesce(a.receipt_id, a.session_id) = p_subject_id and a.request_id = p_request_id
     and a.amount_minor = p_amount_minor and a.measured_minor = p_measured_minor and a.asked_by_member_id = p_member_id
  returning a.approver_member_id into v_approver;
  if v_approver is not null then
    return jsonb_build_object('approved_by', v_approver);
  end if;
  if public.may_decide_own(p_workspace_id, public.counter_second_person_right(p_action), p_member_id) in ('sole', 'test_side') then
    perform public.record_applied_event(p_workspace_id, 'sole_decision', p_member_id, p_member_id,
      jsonb_build_object('what', case p_action when 'refund' then 'till_refund' else 'cash_difference' end,
        'amount_cents', case p_action when 'refund' then p_amount_minor else p_measured_minor end,
        'measured_cents', abs(p_measured_minor),
        'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id),
        'reference', case p_action when 'refund' then (select r.number from public.counter_receipts r where r.id = p_subject_id)
          else (select t.name from public.counter_till_sessions s join public.counter_tills t on t.id = s.till_id where s.id = p_subject_id) end,
        case p_action when 'refund' then 'receipt_id' else 'session_id' end, p_subject_id)
      || case when v_limit is not null then jsonb_build_object('limit_cents', v_limit) else '{}'::jsonb end
      || case when public.is_test_side(p_workspace_id) then '{"test_side": true}'::jsonb else '{}'::jsonb end);
    return '{"decided_alone": true}'::jsonb;
  end if;
  perform public.refuse('DKL24', jsonb_build_object('reason', 'second_person', 'action', p_action), 'a second person approves this at the till');
  return null;
end;
$function$
