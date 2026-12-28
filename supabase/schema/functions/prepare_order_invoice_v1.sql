-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.prepare_order_invoice_v1(p_workspace_id uuid, p_order_id uuid, p_service_date date, p_due_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_draft public.standalone_invoice_drafts;
  v_preview jsonb;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  -- a return order is a document only: it is never invoiced
  if v_o.order_type = 'return' then
    raise exception 'a return order is not invoiced' using errcode = 'DKQ11';
  end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'this order was already invoiced' using errcode = 'DKQ03';
  end if;
  if v_o.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_order_revisions r
                                             where r.order_id = v_o.id and r.status = 'draft'));
  end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order is invoiced' using errcode = 'DKQ03';
  end if;
  v_rev := public.customer_order_in_force(v_o.id);
  select * into v_draft from public.standalone_invoice_drafts d
   where d.origin_order_id = v_o.id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is not null
     and (v_draft.subject_member_id is distinct from v_o.subject_member_id or v_draft.lines is distinct from v_rev.lines) then
    -- an amendment confirmed since the last preview: the draft follows the revision in force
    perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set lines = v_rev.lines, purchase_order = v_rev.buyer_reference
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.order_invoicing', '', true);
  end if;
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (workspace_id, subject_member_id, service_date, due_on, purchase_order, lines, origin_order_id,
       payment_term_profile_id, payment_method)
    values (p_workspace_id, v_o.subject_member_id, p_service_date, p_due_on, v_rev.buyer_reference, v_rev.lines, v_o.id,
            v_rev.payment_term_profile_id, v_rev.header ->> 'payment_method')
    returning * into v_draft;
  else
    perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = p_service_date, due_on = p_due_on, revision = revision + 1,
           payment_term_profile_id = v_rev.payment_term_profile_id, payment_method = v_rev.header ->> 'payment_method'
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.order_invoicing', '', true);
  end if;
  -- the preview runs the real issuer in a block it rolls back: the guard lets it by
  perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.order_invoicing', '', true);
  return jsonb_build_object(
    'draft_id', v_draft.id, 'draft_revision', v_draft.revision, 'order_revision', v_rev.revision,
    'preview', v_preview, 'deposit_rate_changed', public.deposit_rate_changed(v_draft, v_preview), 'deposit', public.quote_deposit_json(v_o.origin_quote_id),
    -- the authoritative difference between what the order froze and what would be issued now
    'accepted_total_cents', v_rev.frozen #>> '{totals,total_cents}',
    'context_changed', (v_preview #>> '{preview,total_cents}') is distinct from (public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_preview #> '{preview,lines}') ->> 'total_cents')
                       or (v_preview #> '{preview,vat_totals}') is distinct from (public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_preview #> '{preview,lines}') -> 'vat_totals'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$function$
