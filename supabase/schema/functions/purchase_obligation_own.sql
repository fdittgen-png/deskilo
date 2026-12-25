-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_obligation_own(p_ob purchase_obligations)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_permission text := 'recordOutgoingPayments';
  v_amount bigint;
  v_rule text;
begin
  if p_ob.state = 'cancelled' or public.mcp_is_delegated() then return null; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_ob.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then return null; end if;
  if p_ob.creditor_member_id = v_me then
    v_amount := public.purchase_amount_functional(p_ob.purchase_id, p_ob.amount_cents, v_me); -- the whole claim: a payment in parts is judged as one
  elsif p_ob.state = 'held' then
    if not exists (select 1 from public.purchase_documents d
                    where d.id = p_ob.purchase_id and v_me in (d.submitter_member_id, d.submitted_by_member_id)) then
      return null;
    end if;
    v_permission := 'approveExpenses';
    v_amount := public.purchase_gross_functional(p_ob.purchase_id, v_me);
  elsif p_ob.creditor_kind = 'supplier' then
    if not public.purchase_needs_other_payer(p_ob, v_me)
       or not exists (select 1 from public.purchase_documents d
                       where d.id = p_ob.purchase_id and d.decided_by_member_id = v_me) then
      return null;
    end if;
    -- no amount: what one person may approve does not lift the rule on who pays
  else
    return null;
  end if;
  v_rule := public.may_decide_own(p_ob.workspace_id, v_permission, v_me, v_amount);
  return jsonb_build_object('rule', v_rule,
      'offset_rule', case when p_ob.creditor_kind = 'member'
        then public.may_decide_own(p_ob.workspace_id, v_permission, v_me, v_amount, p_also => 'issueInvoices') end)
    || case when v_rule is null then public.decision_waits_for(p_ob.workspace_id, v_permission, v_me)
            else '{"who": [], "more": 0}'::jsonb end
    || case when v_rule = 'test_side'
            then jsonb_build_object('live', public.decision_waits_for(p_ob.workspace_id, v_permission, v_me))
            else '{}'::jsonb end;
end;
$function$
