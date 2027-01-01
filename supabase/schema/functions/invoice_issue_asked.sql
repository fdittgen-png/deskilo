-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issue_asked(p_workspace_id uuid, p_member_id uuid, p_period text, p_kind text DEFAULT 'full'::text, p_detailed boolean DEFAULT false, p_allow_zero boolean DEFAULT false, p_buyer_reference text DEFAULT NULL::text, p_purchase_order text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_actor public.members; v_amount int; v_id uuid; v_payload jsonb;
begin
  v_actor := public.my_active_member(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'issueInvoices') then raise exception 'not allowed to issue invoices' using errcode = 'DKN01'; end if;
  if not public.invoice_issuing_enabled(p_workspace_id, p_kind) then
    raise exception 'invoice_essentials_missing'
      using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;

  select coalesce(sum((l->>'amount_cents')::int), 0) into v_amount from jsonb_array_elements(public.invoice_lines_for(p_member_id, p_period, p_kind)) l;
  v_payload := jsonb_build_object('member_id', p_member_id, 'period', p_period, 'kind', p_kind, 'detailed', p_detailed, 'allow_zero', p_allow_zero,
    'buyer_reference', p_buyer_reference, 'purchase_order', p_purchase_order, 'amount_cents', v_amount);
  if public.validation_requires(p_workspace_id, 'invoice_issue', v_amount) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'invoice_issue', 'submitted', v_actor.id, p_member_id, v_payload, 'pending') returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;
  v_id := public.create_invoice(p_workspace_id, p_member_id, p_period, null, p_detailed, p_kind, p_allow_zero, p_buyer_reference, p_purchase_order);
  perform public.record_applied_event(p_workspace_id, 'invoice_issue', v_actor.id, p_member_id, v_payload || jsonb_build_object('invoice_id', v_id));
  return jsonb_build_object('pending', false, 'invoice_id', v_id);
end $function$
