-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decide_purchase_v1(p_workspace_id uuid, p_purchase_id uuid, p_revision integer, p_approve boolean, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  v_gross bigint;
  v_supplier jsonb;
  v_obligation uuid;
  v_result jsonb;
  v_rule text;
begin
  -- Hold the authorization rows for the entire decision transaction. A
  -- revocation and this command serialize on the rows they both update.
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception using errcode = '42501', message = 'purchase decision is not available';
  end if;
  perform 1 from public.workspaces w where w.id = p_workspace_id for share;
  if not found then
    raise exception using errcode = '42501', message = 'purchase decision is not available';
  end if;
  -- The member UPDATE lock also conflicts with the immediate FK KEY SHARE
  -- acquired when a new custom-role assignment is inserted. This prevents a
  -- newly granted role from appearing after the assignment lock scan.
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id
    and m.user_id = auth.uid() for update;
  if v_me is null then
    raise exception using errcode = '42501', message = 'purchase decision is not available';
  end if;
  -- member_custom_permissions reads every role assignment for this member.
  -- Lock definitions first (role deletion cascades to assignments), then
  -- assignments, in a deterministic order before evaluating permission.
  perform r.id from public.workspace_roles r
    join public.workspace_role_members rm on rm.role_id = r.id
   where rm.member_id = v_me order by r.id for share of r;
  perform rm.id from public.workspace_role_members rm
   where rm.member_id = v_me order by rm.id for share;
  if public.feature_effective(p_workspace_id, 'purchases') is not true
      or not coalesce(public.has_permission(p_workspace_id, 'approveExpenses'), false) then
    raise exception using errcode = '42501', message = 'purchase decision is not available';
  end if;
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    raise exception 'you may not decide purchases';
  end if;
  v_digest := md5(v_me::text || p_purchase_id::text || coalesce(p_revision, 0)::text
                  || coalesce(p_approve, false)::text || btrim(coalesce(p_reason, '')));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'decide', v_digest);
  if v_done is not null then return v_done; end if;

  select * into d from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if d.id is null then raise exception 'unknown purchase'; end if;
  if d.kind <> 'bill' then raise exception 'only a supplier bill is decided here'; end if;
  if d.state <> 'pending' then raise exception 'only a purchase awaiting approval is decided'; end if;
  if d.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if d.submitter_member_id = v_me or d.submitted_by_member_id = v_me then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_gross from public.purchase_lines l where l.purchase_id = d.id;
    -- the amount the business allows covers an approval alone: rejecting one's own is for whoever is alone
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, case when p_approve then v_gross end);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must decide a purchase you submitted');
    end if;
  end if;
  if p_approve is null then raise exception 'approve or reject'; end if;
  if not p_approve and btrim(coalesce(p_reason, '')) = '' then
    raise exception 'state why it is rejected';
  end if;

  if p_approve then
    select coalesce(sum(gross_cents), 0) into v_gross
      from public.purchase_lines where purchase_id = d.id;
    select jsonb_build_object('supplier_id', s.id, 'supplier_number', s.supplier_number,
                              'name', s.name, 'tax_identifier', s.tax_identifier,
                              'street', s.street, 'postal_code', s.postal_code,
                              'city', s.city, 'country_code', s.country_code,
                              'bank_revision', s.bank_revision)
      into v_supplier from public.suppliers s
     where s.id = d.supplier_id and s.workspace_id = d.workspace_id;
    if v_supplier is null then raise exception 'unknown supplier'; end if;
    update public.purchase_documents
       set state = 'approved', decided_by_member_id = v_me, decided_at = now(),
           supplier_snapshot = v_supplier,
           recipient_snapshot = (select jsonb_build_object('workspace_id', w.id, 'name', w.name,
                                        'country_code', w.country_code)
                                   from public.workspaces w where w.id = d.workspace_id)
     where id = d.id;
    insert into public.purchase_obligations
      (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency, due_on)
    values (d.workspace_id, d.id, 'supplier', d.supplier_id, v_gross, d.currency, d.due_on)
    returning id into v_obligation;
    -- #4968: a bill whose amount differs from the goods accepted beyond the tolerance stands held
    perform public.purchase_variance_hold(v_obligation);
  else
    update public.purchase_documents
       set state = 'rejected', decided_by_member_id = v_me, decided_at = now(),
           decision_reason = left(btrim(p_reason), 300)
     where id = d.id;
  end if;
  if v_rule = 'sole' then
    perform public.record_sole_decision(p_workspace_id, v_me, case when p_approve then 'bill_approved' else 'bill_rejected' end, v_gross, d.currency, d.id);
  end if;
  v_result := jsonb_build_object('purchase_id', d.id,
    'state', case when p_approve then 'approved' else 'rejected' end,
    'obligation_id', v_obligation);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'decide', v_digest, v_result);
end;
$function$
