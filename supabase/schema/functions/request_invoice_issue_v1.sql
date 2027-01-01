-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_invoice_issue_v1(p_workspace_id uuid, p_member_id uuid, p_period text, p_request_id uuid, p_kind text DEFAULT 'full'::text, p_detailed boolean DEFAULT false, p_allow_zero boolean DEFAULT false, p_buyer_reference text DEFAULT NULL::text, p_purchase_order text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_digest text;
  v_old public.financial_command_receipts;
  v_res jsonb;
begin
  v_actor := public.my_active_member(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed to issue invoices' using errcode = 'DKN01';
  end if;
  if p_request_id is null then raise exception 'a request id is required'; end if;
  v_digest := encode(sha256(convert_to(jsonb_build_object(
    'member_id', p_member_id, 'period', p_period, 'kind', p_kind,
    'detailed', p_detailed, 'allow_zero', p_allow_zero,
    'buyer_reference', p_buyer_reference, 'purchase_order', p_purchase_order
  )::text, 'UTF8')), 'hex');

  perform pg_advisory_xact_lock(hashtextextended(
    'financial_command:' || p_workspace_id::text || ':' || v_actor.id::text
      || ':' || p_request_id::text, 0));
  select * into v_old from public.financial_command_receipts r
   where r.workspace_id = p_workspace_id
     and r.actor_member_id = v_actor.id and r.request_id = p_request_id;
  if found then
    if v_old.command_kind <> 'invoice_issue' or v_old.payload_digest <> v_digest then
      raise exception 'request conflict: this request id was used for another command' using errcode = 'DKG30';
    end if;
    if v_old.state = 'applied' then
      return jsonb_build_object('pending', false, 'invoice_id', v_old.invoice_id, 'replayed', true);
    end if;
    return jsonb_build_object('pending', true, 'event_id', v_old.event_id, 'replayed', true);
  end if;

  v_res := public.invoice_issue_asked(p_workspace_id, p_member_id, p_period, p_kind,
    p_detailed, p_allow_zero, p_buyer_reference, p_purchase_order);
  if (v_res->>'pending')::boolean then
    insert into public.financial_command_receipts
      (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, event_id)
    values (p_workspace_id, v_actor.id, p_request_id, 'invoice_issue', v_digest, 'pending',
      (v_res->>'event_id')::uuid);
  else
    insert into public.financial_command_receipts
      (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id)
    values (p_workspace_id, v_actor.id, p_request_id, 'invoice_issue', v_digest, 'applied',
      (v_res->>'invoice_id')::uuid);
  end if;
  return v_res;
end;
$function$
