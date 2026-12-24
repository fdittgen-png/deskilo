-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_decision_state_v1(p_workspace_id uuid, p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  d public.purchase_documents;
  v_decides boolean;
  v_own boolean;
  v_open boolean;
  v_gross bigint;
  v_rule text;
  v_approve boolean;
begin
  if public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'the decision on this document is not available' using errcode = 'DKN01';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into d from public.purchase_documents where id = p_purchase_id and workspace_id = p_workspace_id;
  v_decides := public.has_permission(p_workspace_id, 'approveExpenses');
  if v_me is null or d.id is null
     or not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'managePurchases')
             or coalesce(d.submitter_member_id = v_me, false)
             or (v_decides and exists (select 1 from public.purchase_approval_eligible(p_workspace_id, v_me) e where e.id = d.id))) then
    raise exception 'the decision on this document is not available' using errcode = 'DKN01';
  end if;
  v_open := (d.kind = 'bill' and d.state = 'pending') or (d.kind = 'credit_note' and d.state = 'draft');
  v_own := coalesce(d.submitter_member_id = v_me, false) or coalesce(d.submitted_by_member_id = v_me, false);
  if v_open and v_own and v_decides then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_gross from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_gross,
      case when d.kind = 'credit_note' then d.currency end); -- each as the function that decides it asks
  end if;
  v_approve := v_open and v_decides and (not v_own or v_rule is not null);
  return jsonb_build_object(
      'purchase_id', d.id, 'revision', d.revision, 'own', v_own, 'rule', v_rule, 'can_approve', v_approve,
      'can_reject', d.kind = 'bill' and v_open and v_decides and (not v_own
                       -- asked without an amount, as decide_purchase_v1 asks it: no limit lets anybody reject their own
                       or public.may_decide_own(p_workspace_id, 'approveExpenses', v_me) is not null),
      'limit', public.purchase_own_limit_units(p_workspace_id),
      'may_set_limit', v_open and v_own and v_decides and public.has_permission(p_workspace_id, 'manageBilling')
                       and public.feature_effective(p_workspace_id, 'configurableSettings')
                       -- the limit would not help a credit note in another currency
                       and (d.kind = 'bill' or d.currency = (select w.currency_code from public.workspaces w where w.id = p_workspace_id)),
      'history', public.purchase_sole_decisions(p_workspace_id, d.id))
    || case when v_open and not v_approve then public.decision_waits_for(p_workspace_id, 'approveExpenses', v_me)
            else '{"who": [], "more": 0}'::jsonb end
    -- the test side answers who would decide on the live side: the people there are the same
    || case when v_rule = 'test_side'
            then jsonb_build_object('live', public.decision_waits_for(p_workspace_id, 'approveExpenses', v_me))
            else '{}'::jsonb end;
end;
$function$
