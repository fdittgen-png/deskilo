-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_withdrawal_settle_v1(p_workspace_id uuid, p_notice_id uuid, p_action text, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n public.session_withdrawal_notices;
  v_state text;
  v_note text := btrim(coalesce(p_note, ''));
  v_step text;
  v_me public.members;
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKN01', null, 'a notice is settled by whoever manages the billing');
  end if;
  if p_action in ('accept', 'retry') and not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'a credit note is issued by whoever may issue invoices');
  end if;
  select * into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into v_n from public.session_withdrawal_notices n where n.workspace_id = p_workspace_id and n.id = p_notice_id;
  if v_n.id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'no such notice');
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_withdrawal:' || v_n.purchase_id::text, 0));
  v_state := public.session_withdrawal_state(v_n.id);
  select s.step into v_step from public.session_withdrawal_steps s where s.notice_id = v_n.id order by s.ord desc limit 1;
  if v_state in ('settled', 'declined') and (v_step = p_action or (v_step = 'declined' and p_action = 'decline')) then
    return jsonb_build_object('id', v_n.id, 'state', v_state);
  end if;
  if not coalesce((v_state = 'to_decide' and p_action in ('accept', 'decline'))
                  or (v_state = 'credit_open' and p_action in ('retry', 'by_hand'))
                  or (v_state = 'refund_open' and p_action in ('refunded', 'kept_as_credit')), false)
     or char_length(v_note) > 200 or (p_action in ('decline', 'by_hand') and v_note = '') then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'the notice does not stand where this action applies');
  end if;
  if p_action <> 'retry' then
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, note, by_member_id)
    values (v_n.workspace_id, v_n.id, v_n.account_id,
            case p_action when 'accept' then 'accepted' when 'decline' then 'declined' else p_action end, v_note, v_me.id);
  end if;
  if p_action in ('accept', 'retry') then
    perform public.session_withdrawal_follow(v_n.id, v_me);
  end if;
  return jsonb_build_object('id', v_n.id, 'state', public.session_withdrawal_state(v_n.id));
end;
$function$
