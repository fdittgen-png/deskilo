-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_document_payment_terms_v1(p_workspace_id uuid, p_document text, p_document_id uuid, p_profile_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rev public.customer_quote_revisions;
  v_draft public.standalone_invoice_drafts;
  v_order_rev public.customer_order_revisions;
begin
  if p_document not in ('quote', 'invoice_draft', 'order') then
    raise exception 'a quote or an invoice draft names its payment terms' using errcode = 'DKX03', detail = 'document_unknown';
  end if;
  if p_document = 'order' then
    perform public.customer_order_actor(p_workspace_id);
  elsif p_document = 'quote' then
    perform public.customer_quote_actor(p_workspace_id);
  else
    perform public.issuing_member(p_workspace_id);
  end if;
  if not public.feature_effective(p_workspace_id, 'paymentTermProfiles') then
    raise exception 'the payment-term profiles are off' using errcode = 'DKX03', detail = 'feature_disabled';
  end if;
  if p_profile_id is not null and not exists (
       select 1 from public.payment_term_profiles p
        where p.id = p_profile_id and p.workspace_id = p_workspace_id and p.retired_at is null) then
    raise exception 'a payment-term profile belongs to its business' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  -- #4623 SO3: an order names its terms while its revision is a draft
  if p_document = 'order' then
    select r.* into v_order_rev from public.customer_order_revisions r
      join public.customer_orders o on o.id = r.order_id
     where o.id = p_document_id and o.workspace_id = p_workspace_id
     order by r.revision desc limit 1
     for update of r;
    if v_order_rev.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
    if v_order_rev.status <> 'draft' then
      raise exception 'a confirmed revision cannot be edited: amend the order' using errcode = 'DKQ05';
    end if;
    update public.customer_order_revisions set payment_term_profile_id = p_profile_id where id = v_order_rev.id;
    return jsonb_build_object('document_id', p_document_id, 'revision', v_order_rev.revision,
                              'payment_term_profile_id', p_profile_id);
  end if;
  if p_document = 'quote' then
    select r.* into v_rev from public.customer_quote_revisions r
      join public.customer_quotes q on q.id = r.quote_id
     where q.id = p_document_id and q.workspace_id = p_workspace_id
     order by r.revision desc limit 1
     for update of r;
    if v_rev.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
    if v_rev.status <> 'draft' then
      raise exception 'a sent revision cannot be edited: amend the quote' using errcode = 'DKQ05';
    end if;
    update public.customer_quote_revisions set payment_term_profile_id = p_profile_id where id = v_rev.id;
    return jsonb_build_object('document_id', p_document_id, 'revision', v_rev.revision,
                              'payment_term_profile_id', p_profile_id);
  end if;
  select * into v_draft from public.standalone_invoice_drafts d
   where d.id = p_document_id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_unknown';
  end if;
  if v_draft.status <> 'draft' then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_closed';
  end if;
  -- a draft made from a quote takes the quote's terms: quote_draft_guard refuses it (DKQ09)
  update public.standalone_invoice_drafts set payment_term_profile_id = p_profile_id where id = v_draft.id;
  return jsonb_build_object('document_id', p_document_id, 'revision', v_draft.revision,
                            'payment_term_profile_id', p_profile_id);
end
$function$
