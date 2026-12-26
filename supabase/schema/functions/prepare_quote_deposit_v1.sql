-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.prepare_quote_deposit_v1(p_workspace_id uuid, p_quote_id uuid, p_percent numeric, p_amount_minor bigint, p_due_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_draft public.standalone_invoice_drafts;
  v_id uuid;
  v_new jsonb;
  v_preview jsonb;
begin
  perform public.customer_quote_actor(p_workspace_id);
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  v_q := public.quote_deposit_quote(p_workspace_id, p_quote_id);
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_q.id;
  select * into v_draft from public.standalone_invoice_drafts d
   where d.deposit_quote_id = v_q.id and d.workspace_id = p_workspace_id and d.status = 'draft' for update;
  v_id := coalesce(v_draft.id, gen_random_uuid());
  v_new := public.quote_deposit_draft_lines(v_q, v_id, p_percent, p_amount_minor);
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (id, workspace_id, subject_member_id, service_date, due_on, buyer_reference, purchase_order, lines, deposit_quote_id)
    values (v_id, p_workspace_id, v_q.subject_member_id, public.workspace_today(p_workspace_id), p_due_on,
            v_rev.buyer_reference, v_rev.purchase_order, v_new -> 'lines', v_q.id)
    returning * into v_draft;
  else
    perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = public.workspace_today(p_workspace_id), due_on = p_due_on, lines = v_new -> 'lines',
           revision = revision + 1
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.quote_conversion', '', true);
  end if;
  -- the preview runs the real issuer in a block it rolls back: the guard lets it by
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.quote_conversion', '', true);
  return jsonb_build_object(
    'draft_id', v_draft.id, 'draft_revision', v_draft.revision, 'amount_minor', v_new -> 'amount_minor',
    'percent', trim_scale(p_percent), 'preview', v_preview,
    'context_changed', not public.quote_deposit_as_asked(v_preview -> 'preview', v_new -> 'split'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$function$
