-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.issue_standalone_invoice_v1(p_workspace_id uuid, p_draft_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_draft public.standalone_invoice_drafts;
  v_digest text;
  v_id uuid;
  v_number text;
begin
  v_actor := public.issuing_member(p_workspace_id);

  if not public.feature_effective(p_workspace_id, 'standaloneInvoicing') then
    raise exception 'invoice_essentials_missing'
      using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  if p_request_id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'request_id_required';
  end if;
  v_digest := encode(sha256(convert_to(jsonb_build_object(
    'draft_id', p_draft_id, 'revision', p_revision)::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, v_actor.id, p_request_id,
    'standalone_invoice_issue', v_digest);
  if v_id is not null then
    select number into v_number from public.invoices where id = v_id;
    return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', true);
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_draft from public.standalone_invoice_drafts d
   where d.id = p_draft_id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_unknown';
  end if;
  if v_draft.revision is distinct from p_revision then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_stale';
  end if;
  v_id := public.standalone_invoice_issue_core(p_workspace_id, v_actor, v_draft);
  perform public.standalone_invoice_goods_post(p_workspace_id, v_actor.id, v_id);
  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id)
  values (p_workspace_id, v_actor.id, p_request_id, 'standalone_invoice_issue', v_digest, 'applied', v_id);
  select number into v_number from public.invoices where id = v_id;
  return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', false);
end $function$
