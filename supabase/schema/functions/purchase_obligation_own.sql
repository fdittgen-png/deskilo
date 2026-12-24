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
  v_checked bigint;
begin
  if p_ob.state = 'cancelled' or public.mcp_is_delegated() then return null; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_ob.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then return null; end if;
  if p_ob.creditor_member_id = v_me then
    v_amount := p_ob.amount_cents; -- the whole claim: a payment in parts is judged as one
  elsif p_ob.state = 'held' then
    if not exists (select 1 from public.purchase_documents d
                    where d.id = p_ob.purchase_id and v_me in (d.submitter_member_id, d.submitted_by_member_id)) then
      return null;
    end if;
    v_permission := 'approveExpenses';
    select coalesce(sum(l.gross_cents), 0)::bigint into v_amount
      from public.purchase_lines l where l.purchase_id = p_ob.purchase_id;
  elsif p_ob.creditor_kind = 'supplier' then
    v_checked := coalesce((public.setting_value(p_ob.workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0);
    if v_checked = 0
       or p_ob.amount_cents < v_checked * power(10, public.currency_minor_digits(
            (select w.currency_code from public.workspaces w where w.id = p_ob.workspace_id)))::bigint
       or not exists (select 1 from public.purchase_documents d
                       where d.id = p_ob.purchase_id and d.decided_by_member_id = v_me) then
      return null;
    end if;
    -- no amount: what one person may approve does not lift the rule on who pays
  else
    return null;
  end if;
  v_rule := public.may_decide_own(p_ob.workspace_id, v_permission, v_me, v_amount, p_ob.currency);
  return jsonb_build_object('rule', v_rule,
      'offset_rule', case when p_ob.creditor_kind = 'member'
        then public.may_decide_own(p_ob.workspace_id, v_permission, v_me, v_amount, p_ob.currency, 'issueInvoices') end)
    || case when v_rule is null then public.decision_waits_for(p_ob.workspace_id, v_permission, v_me)
            else '{"who": [], "more": 0}'::jsonb end
    || case when v_rule = 'test_side'
            then jsonb_build_object('live', public.decision_waits_for(p_ob.workspace_id, v_permission, v_me))
            else '{}'::jsonb end;
end;
$function$
