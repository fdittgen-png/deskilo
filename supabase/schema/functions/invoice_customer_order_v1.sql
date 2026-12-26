-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_draft_revision integer, p_request_id uuid, p_reviewed_digest text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_done public.customer_order_invoicings;
  v_draft public.standalone_invoice_drafts;
  v_prep jsonb;
  v_digest text;
  v_res jsonb;
  v_inv public.invoices;
  v_quote_rev uuid;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  if p_request_id is null then
    raise exception 'a request identity is needed' using errcode = 'DKQ06', detail = 'request_id';
  end if;
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  -- a return order is a document only: it is never invoiced
  if v_o.order_type = 'return' then
    raise exception 'a return order is not invoiced' using errcode = 'DKQ11';
  end if;
  select * into v_done from public.customer_order_invoicings i where i.order_id = v_o.id;
  if v_done.order_id is not null then
    select * into v_inv from public.invoices where id = v_done.invoice_id;
    return jsonb_build_object('invoice_id', v_done.invoice_id, 'number', v_inv.number, 'replayed', true);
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
  if v_draft.id is null then
    raise exception 'prepare the invoice first' using errcode = 'DKQ03';
  end if;
  if v_draft.revision is distinct from p_draft_revision then
    raise exception 'the invoice draft changed since it was previewed' using errcode = 'DKQ02';
  end if;
  if v_draft.subject_member_id is distinct from v_o.subject_member_id or v_draft.lines is distinct from v_rev.lines then
    raise exception 'the invoice draft no longer matches the order' using errcode = 'DKQ02';
  end if;
  perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  v_rev.frozen := jsonb_set(v_rev.frozen, '{totals}', public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_prep #> '{preview,lines}'));
  perform set_config('deskilo.order_invoicing', '', true);
  v_digest := encode(sha256(convert_to(coalesce((v_prep -> 'preview')::text, ''), 'UTF8')), 'hex');
  if jsonb_array_length(v_prep -> 'missing') = 0
     and ((v_prep #>> '{preview,total_cents}') is distinct from (v_rev.frozen #>> '{totals,total_cents}')
          or (v_prep #> '{preview,vat_totals}') is distinct from (v_rev.frozen #> '{totals,vat_totals}'))
     and p_reviewed_digest is distinct from v_digest then
    raise exception 'the invoice differs from what the order froze: review it first'
      using errcode = 'DKQ08', detail = v_digest;
  end if;
  perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
  v_res := public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision, p_request_id);
  perform set_config('deskilo.order_invoicing', '', true);
  insert into public.customer_order_invoicings
    (order_id, workspace_id, revision_id, draft_id, invoice_id, line_map, invoiced_by_member_id)
  values (v_o.id, p_workspace_id, v_rev.id, v_draft.id, (v_res ->> 'invoice_id')::uuid,
          (select coalesce(jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id')), '[]'::jsonb)
             from jsonb_array_elements(v_rev.lines) l),
          v_actor.id);
  update public.customer_orders set status = 'invoiced' where id = v_o.id;
  -- the quote behind the order: its one initial invoice is this one
  if v_o.origin_quote_id is not null then
    select d.revision_id into v_quote_rev from public.customer_quote_decisions d where d.quote_id = v_o.origin_quote_id;
    insert into public.customer_quote_conversions
      (quote_id, workspace_id, revision_id, draft_id, invoice_id, line_map, converted_by_member_id)
    values (v_o.origin_quote_id, p_workspace_id, v_quote_rev, v_draft.id, (v_res ->> 'invoice_id')::uuid,
            (select coalesce(jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id')), '[]'::jsonb)
               from jsonb_array_elements(v_rev.lines) l),
            v_actor.id);
    update public.customer_quotes set status = 'converted' where id = v_o.origin_quote_id;
  end if;
  return v_res;
end
$function$
