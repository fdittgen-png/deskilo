-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.prepare_quote_conversion_v1(p_workspace_id uuid, p_quote_id uuid, p_service_date date, p_due_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_draft public.standalone_invoice_drafts;
  v_preview jsonb;
begin
  perform public.customer_quote_actor(p_workspace_id);
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  if exists (select 1 from public.customer_quote_conversions c where c.quote_id = v_q.id) then
    raise exception 'this quote was already converted' using errcode = 'DKQ03';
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
  if v_draft.id is not null and v_draft.status = 'issued' then
    raise exception 'the invoice of this quote was already issued' using errcode = 'DKQ03';
  end if;
  if v_draft.id is not null
     and (v_draft.subject_member_id is distinct from v_q.subject_member_id
          or v_draft.lines is distinct from v_rev.lines) then
    raise exception 'the invoice draft no longer matches the accepted quote' using errcode = 'DKQ02';
  end if;
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (workspace_id, subject_member_id, service_date, due_on, buyer_reference, purchase_order, lines, origin_quote_id, payment_term_profile_id)
    values (p_workspace_id, v_q.subject_member_id, p_service_date, p_due_on,
            v_rev.buyer_reference, v_rev.purchase_order, v_rev.lines, v_q.id, v_rev.payment_term_profile_id)
    returning * into v_draft;
  else
    perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = p_service_date, due_on = p_due_on, revision = revision + 1,
           payment_term_profile_id = v_rev.payment_term_profile_id
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.quote_conversion', '', true);
  end if;
  -- the preview runs the real issuer in a block it rolls back: the guard lets it by
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.quote_conversion', '', true);
  return jsonb_build_object(
    'draft_id', v_draft.id, 'draft_revision', v_draft.revision, 'quote_revision', v_rev.revision,
    'preview', v_preview, 'deposit_rate_changed', public.deposit_rate_changed(v_draft, v_preview), 'deposit', public.quote_deposit_json(v_q.id),
    -- the authoritative difference between what was accepted and what would be issued now
    'accepted_total_cents', v_rev.frozen #>> '{totals,total_cents}',
    'context_changed', (v_preview #>> '{preview,total_cents}') is distinct from (public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_preview #> '{preview,lines}') ->> 'total_cents')
                       or (v_preview #> '{preview,vat_totals}') is distinct from (public.document_totals_less_deposit(v_rev.frozen -> 'totals', v_preview #> '{preview,lines}') -> 'vat_totals'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$function$
