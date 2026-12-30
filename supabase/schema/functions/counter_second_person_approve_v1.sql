-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_second_person_approve_v1(p_workspace_id uuid, p_request_id uuid, p_action text, p_subject_id uuid, p_amount_minor bigint, p_approver_member_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_right text;
  v_me uuid;
  v_receipt public.counter_receipts;
  v_session public.counter_till_sessions;
  v_measured bigint;
  v_answer text;
  v_id uuid;
begin
  if p_action = 'refund' then
    v_me := public.counter_actor(p_workspace_id);
    if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
      raise exception 'not allowed to give money back' using errcode = 'DKN01';
    end if;
  else
    v_me := public.counter_till_or_finance_actor(p_workspace_id);
  end if;
  -- only now: whoever may not ask learns nothing about which actions there are
  v_right := public.counter_second_person_right(p_action);
  if p_request_id is null or p_subject_id is null or p_approver_member_id is null or p_amount_minor is null
     or p_amount_minor < 0 or (p_action = 'refund' and p_amount_minor = 0) then
    perform public.refuse('DKL02', '{"reason": "second_person_shape"}'::jsonb, 'an approval names its request, what it is for, the amount and the second person');
  end if;
  if p_action = 'refund' then
    -- the receipt says what is given back: a correction pays back a sale, a payment of an invoice goes back whole
    select * into v_receipt from public.counter_receipts x where x.id = p_subject_id and x.workspace_id = p_workspace_id;
    if v_receipt.kind = 'sale' and v_receipt.state in ('draft', 'ended') and public.counter_card_to_give_back(v_receipt.id) > 0 then
      null;
    elsif v_receipt.id is null or v_receipt.kind not in ('correction', 'payment') or v_receipt.state <> 'finalized'
       or (v_receipt.kind = 'payment' and (v_receipt.source_kind <> 'invoice' or v_receipt.corrects_receipt_id is not null)) then
      raise exception 'a refund follows a finalized correction or a payment of an invoice' using errcode = 'DKL04';
    end if;
    v_measured := case v_receipt.kind when 'sale' then public.counter_card_given_back(v_receipt.id) + p_amount_minor when 'payment' then public.counter_invoice_given_back(p_workspace_id, v_receipt.source_ref::uuid) + v_receipt.total_minor
                    else public.counter_sale_given_back(v_receipt) + p_amount_minor end;
  else
    select * into v_session from public.counter_till_sessions s where s.id = p_subject_id and s.workspace_id = p_workspace_id;
    if v_session.id is null or v_session.state <> 'open' then
      raise exception 'this session is not open' using errcode = 'DKL12',
        detail = jsonb_build_object('reason', case when v_session.id is null then 'session_unknown' else 'closed' end)::text;
    end if;
    if v_session.opened_by_member_id is distinct from v_me and not public.has_permission(p_workspace_id, 'viewFinances') then
      raise exception 'a session is closed by whoever opened it, or by someone who may see the finances' using errcode = 'DKN01';
    end if;
    v_measured := p_amount_minor - (public.counter_session_cash(v_session.id) ->> 'expected_minor')::bigint;
  end if;
  -- the second person is another account than the one who asks
  v_answer := case when exists (select 1 from public.members m where m.id = p_approver_member_id and m.user_id = auth.uid())
                then 'not_allowed'
                else public.counter_approver_answer(p_workspace_id, p_approver_member_id, v_right, p_pin) end;
  if v_answer in ('not_allowed', 'locked') then
    return jsonb_build_object('ok', false, 'reason', v_answer);
  end if;
  insert into public.counter_second_person_approvals (workspace_id, action, receipt_id, session_id, request_id, amount_minor,
                                                      measured_minor, approver_member_id, asked_by_member_id, outcome)
  values (p_workspace_id, p_action, v_receipt.id, v_session.id, p_request_id, p_amount_minor, v_measured,
          p_approver_member_id, v_me, v_answer)
  returning id into v_id;
  if v_answer <> 'approved' then
    return jsonb_build_object('ok', false, 'reason', 'wrong_pin');
  end if;
  return jsonb_build_object('ok', true, 'approval_id', v_id);
end;
$function$
