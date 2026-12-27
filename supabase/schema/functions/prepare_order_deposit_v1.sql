-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.prepare_order_deposit_v1(p_workspace_id uuid, p_order_id uuid, p_percent numeric, p_amount_minor bigint, p_due_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_draft public.standalone_invoice_drafts;
  v_id uuid;
  v_new jsonb;
  v_preview jsonb;
begin
  perform public.customer_order_actor(p_workspace_id);
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  v_o := public.order_deposit_order(p_workspace_id, p_order_id);
  v_rev := public.customer_order_in_force(v_o.id);
  select * into v_draft from public.standalone_invoice_drafts d where d.deposit_order_id = v_o.id and d.status = 'draft' for update;
  v_id := coalesce(v_draft.id, gen_random_uuid());
  perform public.order_deposit_asked_refused(v_o, coalesce(p_amount_minor, round((v_rev.frozen #>> '{totals,total_cents}')::bigint * p_percent / 100)::bigint));
  v_new := public.order_deposit_draft_lines(v_o, v_id, p_percent, p_amount_minor);
  perform set_config('deskilo.quote_conversion', v_id::text, true);
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (id, workspace_id, subject_member_id, service_date, due_on, purchase_order, lines, deposit_order_id)
    values (v_id, p_workspace_id, v_o.subject_member_id, public.workspace_today(p_workspace_id), p_due_on, v_rev.buyer_reference,
            v_new -> 'lines', v_o.id) returning * into v_draft;
  else
    update public.standalone_invoice_drafts set service_date = public.workspace_today(p_workspace_id), due_on = p_due_on,
           lines = v_new -> 'lines', revision = revision + 1 where id = v_id returning * into v_draft;
  end if;
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_id, v_draft.revision);
  perform set_config('deskilo.quote_conversion', '', true);
  return jsonb_build_object('draft_id', v_id, 'draft_revision', v_draft.revision, 'amount_minor', v_new -> 'amount_minor',
    'percent', trim_scale(p_percent), 'preview', v_preview,
    'context_changed', not public.quote_deposit_as_asked(v_preview -> 'preview', v_new -> 'split'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$function$
