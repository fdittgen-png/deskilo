-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_invoice_void(p_invoice_id uuid, p_reason text DEFAULT ''::text, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_inv public.invoices; v_actor public.members; v_id uuid; v_payload jsonb;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKB02'; end if;
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then raise exception 'not allowed to void invoices' using errcode = 'DKN01'; end if;
  perform public.invoice_goods_answers_check(v_inv.workspace_id, p_invoice_id, p_goods);
  v_payload := jsonb_build_object('invoice_id', p_invoice_id, 'number', v_inv.number, 'amount_cents', abs(v_inv.total_cents), 'reason', left(coalesce(p_reason, ''), 300))
    || case when p_goods is null then '{}'::jsonb else jsonb_build_object('goods', p_goods) end;
  if public.validation_requires(v_inv.workspace_id, 'invoice_void', abs(v_inv.total_cents)) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_inv.workspace_id, 'invoice_void', 'submitted', v_actor.id, v_inv.member_id, v_payload, 'pending') returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;
  perform public.void_invoice(p_invoice_id, p_goods);
  perform public.record_applied_event(v_inv.workspace_id, 'invoice_void', v_actor.id, v_inv.member_id, v_payload);
  return jsonb_build_object('pending', false);
end $function$
