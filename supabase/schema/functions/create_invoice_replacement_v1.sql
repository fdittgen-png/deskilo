-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_invoice_replacement_v1(p_workspace_id uuid, p_member_id uuid, p_period text, p_replaces uuid, p_request_id uuid, p_detailed boolean DEFAULT false, p_kind text DEFAULT 'full'::text, p_buyer_reference text DEFAULT ''::text, p_purchase_order text DEFAULT ''::text, p_correction_reason text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_digest text;
  v_id uuid;
begin
  v_actor := public.issuing_member(p_workspace_id);
  if p_request_id is null then raise exception 'a request id is required'; end if;
  if p_replaces is null then raise exception 'a replacement names the invoice it replaces'; end if;
  v_digest := encode(sha256(convert_to(jsonb_build_object(
    'member_id', p_member_id, 'period', p_period, 'replaces', p_replaces,
    'detailed', p_detailed, 'kind', p_kind,
    'buyer_reference', coalesce(p_buyer_reference, ''),
    'purchase_order', coalesce(p_purchase_order, ''),
    'correction_reason', coalesce(p_correction_reason, '')
  )::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, v_actor.id, p_request_id,
    'invoice_replace', v_digest);
  if v_id is not null then return v_id; end if;
  v_id := public.create_invoice(p_workspace_id, p_member_id, p_period, p_replaces,
    p_detailed, p_kind, false, coalesce(p_buyer_reference, ''), coalesce(p_purchase_order, ''),
    coalesce(p_correction_reason, ''));
  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id)
  values (p_workspace_id, v_actor.id, p_request_id, 'invoice_replace', v_digest, 'applied', v_id);
  return v_id;
end;
$function$
