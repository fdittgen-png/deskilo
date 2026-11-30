-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.settle_invoices_v1(p_workspace_id uuid, p_member_id uuid, p_invoice_ids uuid[], p_request_id uuid, p_note text DEFAULT ''::text)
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
  v_digest := encode(sha256(convert_to(jsonb_build_object(
    'member_id', p_member_id,
    'invoice_ids', (select coalesce(jsonb_agg(x order by x), '[]'::jsonb)
                      from unnest(p_invoice_ids) x),
    'note', coalesce(p_note, '')
  )::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, v_actor.id, p_request_id,
    'settle_invoices', v_digest);
  if v_id is not null then return v_id; end if;
  v_id := public.settle_invoices(p_workspace_id, p_member_id, p_invoice_ids, coalesce(p_note, ''));
  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id)
  values (p_workspace_id, v_actor.id, p_request_id, 'settle_invoices', v_digest, 'applied', v_id);
  return v_id;
end;
$function$
