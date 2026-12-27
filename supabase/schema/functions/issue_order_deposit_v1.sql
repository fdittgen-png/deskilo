-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.issue_order_deposit_v1(p_workspace_id uuid, p_order_id uuid, p_draft_revision integer, p_request_id uuid, p_reviewed_digest text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members := public.customer_order_actor(p_workspace_id);
  v_o public.customer_orders;
  v_draft public.standalone_invoice_drafts;
  v_percent numeric;
  v_new jsonb;
  v_prep jsonb;
  v_digest text;
  v_res jsonb;
begin
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  if p_request_id is null then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'request_id'), 'a request identity is needed');
  end if;
  select d.* into v_draft from public.financial_command_receipts r
    join public.standalone_invoice_drafts d on d.issued_invoice_id = r.invoice_id and d.deposit_order_id = p_order_id
   where r.workspace_id = p_workspace_id and r.actor_member_id = v_actor.id and r.request_id = p_request_id;
  if v_draft.id is not null then
    return public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, p_draft_revision, p_request_id);
  end if;
  v_o := public.order_deposit_order(p_workspace_id, p_order_id);
  select * into v_draft from public.standalone_invoice_drafts d where d.deposit_order_id = v_o.id and d.status = 'draft' for update;
  if v_draft.id is null then perform public.refuse('DKQ03', null, 'prepare the deposit first'); end if;
  if v_draft.revision is distinct from p_draft_revision then
    perform public.refuse('DKQ02', null, 'the deposit changed since it was previewed');
  end if;
  -- worked out again from what is in force now: a payment or an amendment since the preview makes another deposit
  v_percent := (v_draft.lines #>> '{0,deposit,percent}')::numeric;
  v_new := public.order_deposit_draft_lines(v_o, v_draft.id, v_percent, case when v_percent is null then (
    select sum(round((l ->> 'unit_price')::numeric * power(10::numeric, public.currency_minor_digits(w.currency_code))))::bigint
      from public.workspaces w, jsonb_array_elements(v_draft.lines) l where w.id = p_workspace_id) end);
  if v_draft.lines is distinct from v_new -> 'lines' then
    perform public.refuse('DKQ02', null, 'the deposit no longer matches the order');
  end if;
  perform public.order_deposit_asked_refused(v_o, (v_new ->> 'amount_minor')::bigint);
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  v_digest := encode(sha256(convert_to(coalesce((v_prep -> 'preview')::text, ''), 'UTF8')), 'hex');
  if jsonb_array_length(v_prep -> 'missing') = 0 and not public.quote_deposit_as_asked(v_prep -> 'preview', v_new -> 'split')
     and p_reviewed_digest is distinct from v_digest then
    perform public.refuse('DKQ08', jsonb_build_object('digest', v_digest), 'the deposit differs from what was asked: review it first');
  end if;
  v_res := public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision, p_request_id);
  perform set_config('deskilo.quote_conversion', '', true);
  insert into public.customer_quote_deposits (workspace_id, quote_id, order_id, invoice_id, percent, amount_minor, currency, asked_by_member_id)
  select p_workspace_id, v_o.origin_quote_id, v_o.id, i.id, v_percent, i.total_cents, i.currency, v_actor.id
    from public.invoices i where i.id = (v_res ->> 'invoice_id')::uuid;
  return v_res;
end
$function$
