-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.convert_customer_quote_v1(p_workspace_id uuid, p_quote_id uuid, p_draft_revision integer, p_request_id uuid, p_reviewed_digest text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_conv public.customer_quote_conversions;
  v_draft public.standalone_invoice_drafts;
  v_prep jsonb;
  v_res jsonb;
  v_inv public.invoices;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  if p_request_id is null then
    raise exception 'a request identity is needed' using errcode = 'DKQ06', detail = 'request_id';
  end if;
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  select * into v_conv from public.customer_quote_conversions c where c.quote_id = v_q.id;
  if v_conv.quote_id is not null then
    select * into v_inv from public.invoices where id = v_conv.invoice_id;
    return jsonb_build_object('invoice_id', v_conv.invoice_id, 'number', v_inv.number, 'replayed', true);
  end if;
  if v_q.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then
    raise exception 'only an accepted quote is converted' using errcode = 'DKQ03';
  end if;
  -- #4623: a quote with an order that stands is invoiced from its order
  if exists (select 1 from public.customer_orders o
              where o.origin_quote_id = v_q.id and o.status <> 'cancelled') then
    raise exception 'this quote has an order: invoice the order' using errcode = 'DKQ03';
  end if;
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_q.id;
  select * into v_draft from public.standalone_invoice_drafts d
   where d.origin_quote_id = v_q.id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is null then
    raise exception 'prepare the conversion first' using errcode = 'DKQ03';
  end if;
  if v_draft.revision is distinct from p_draft_revision then
    raise exception 'the invoice draft changed since it was previewed' using errcode = 'DKQ02';
  end if;
  if v_draft.subject_member_id is distinct from v_q.subject_member_id
     or v_draft.lines is distinct from v_rev.lines then
    raise exception 'the invoice draft no longer matches the accepted quote' using errcode = 'DKQ02';
  end if;
  -- A draft that was issued some other way (before the guard below existed) is
  -- recorded as this quote's conversion, never issued a second time.
  if v_draft.status = 'issued' then
    select * into v_inv from public.invoices where id = v_draft.issued_invoice_id;
    v_res := jsonb_build_object('invoice_id', v_draft.issued_invoice_id, 'number', v_inv.number);
  else
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  v_rev.frozen := jsonb_set(v_rev.frozen, '{totals}', public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_prep #> '{preview,lines}'));
  perform set_config('deskilo.quote_conversion', '', true);
  if jsonb_array_length(v_prep -> 'missing') = 0
     and ((v_prep #>> '{preview,total_cents}') is distinct from (v_rev.frozen #>> '{totals,total_cents}')
          or (v_prep #> '{preview,vat_totals}') is distinct from (v_rev.frozen #> '{totals,vat_totals}'))
     and p_reviewed_digest is distinct from
         encode(sha256(convert_to(coalesce((v_prep -> 'preview')::text, ''), 'UTF8')), 'hex') then
    raise exception 'the invoice differs from what was accepted: review it first'
      using errcode = 'DKQ08',
            detail = encode(sha256(convert_to(coalesce((v_prep -> 'preview')::text, ''), 'UTF8')), 'hex');
  end if;
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_res := public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision, p_request_id);
  perform set_config('deskilo.quote_conversion', '', true);
  end if;
  insert into public.customer_quote_conversions
    (quote_id, workspace_id, revision_id, draft_id, invoice_id, line_map, converted_by_member_id)
  values (v_q.id, p_workspace_id, v_rev.id, v_draft.id, (v_res ->> 'invoice_id')::uuid,
          (select coalesce(jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id')), '[]'::jsonb)
             from jsonb_array_elements(v_rev.lines) l),
          v_actor.id);
  update public.customer_quotes set status = 'converted' where id = v_q.id;
  return v_res;
end
$function$
